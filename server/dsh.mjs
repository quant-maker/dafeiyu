// DSH 遥控桥：让手机上的「大肥鱼」能指挥电脑上真正的 DSH 干活。
//
// 协议侧只做一件事——把 `dsh --profile acp` 的 stdio JSON-RPC 摊平成 HTTP：
//   手机 POST /dsh/task        -> 起一个会话、把任务交给 ACP
//   手机 GET  /dsh/events      -> 增量拉日志（文本、思考、工具调用、用量、审批）
//   手机 POST /dsh/answer      -> 回答审批（允许/拒绝）
//   手机 POST /dsh/cancel      -> 叫停
//
// 为什么要桥：ACP 说 stdio，手机连不上 stdin；而 `dsh web` 的 /api 是按版本
// 生成的私有 RPC（Typert 描述符），第三方接它等于每次升级都要跟着改。
import { spawn } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'

const IDLE_RESTART_MS = 1500
const PERMISSION_TIMEOUT_MS = 180_000
const MAX_EVENTS = 4000

/** 一层薄薄的 ACP 客户端：行分隔 JSON-RPC，请求/通知分开走。 */
class AcpClient {
  constructor(opts) {
    this.opts = opts
    this.child = null
    this.buf = ''
    this.nextId = 1
    this.pending = new Map()
    this.onNotification = () => {}
    this.onExit = () => {}
    this.ready = false
  }

  command() {
    if (process.platform === 'win32') {
      return {
        file: process.env.COMSPEC || 'cmd.exe',
        args: ['/c', this.opts.dshBin, '--profile', 'acp', ...this.opts.patchArgs],
      }
    }
    return { file: this.opts.dshBin, args: ['--profile', 'acp', ...this.opts.patchArgs] }
  }

  start() {
    const { file, args } = this.command()
    const env = { ...process.env, ...(this.opts.env || {}) }
    this.child = spawn(file, args, { cwd: this.opts.spawnCwd, stdio: ['pipe', 'pipe', 'pipe'], env })
    this.child.stdout.setEncoding('utf8')
    this.child.stdout.on('data', (chunk) => this._feed(chunk))
    this.child.stderr.setEncoding('utf8')
    this.child.stderr.on('data', (d) => {
      const line = String(d).trim()
      if (line) this.opts.log?.(`[dsh] ${line.slice(0, 400)}`)
    })
    this.child.on('exit', (code) => {
      this.ready = false
      for (const { reject } of this.pending.values()) reject(new Error(`dsh 退出了（${code}）`))
      this.pending.clear()
      this.onExit(code)
    })
    this.child.on('error', (e) => this.opts.log?.(`[dsh] spawn failed: ${e.message}`))
  }

  _feed(chunk) {
    this.buf += chunk
    let nl
    while ((nl = this.buf.indexOf('\n')) >= 0) {
      const line = this.buf.slice(0, nl).trim()
      this.buf = this.buf.slice(nl + 1)
      if (!line) continue
      let msg
      try {
        msg = JSON.parse(line)
      } catch {
        continue // dsh 偶尔在 stdout 里漏日志，忽略掉就行
      }
      if (msg.id != null && msg.method == null) {
        const wait = this.pending.get(msg.id)
        if (!wait) continue
        this.pending.delete(msg.id)
        if (msg.error) wait.reject(new Error(msg.error.message || 'dsh 报错'))
        else wait.resolve(msg.result)
        continue
      }
      if (msg.method) this.onNotification(msg)
    }
  }

  request(method, params, timeoutMs = 120_000) {
    const id = this.nextId++
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id)
        reject(new Error(`${method} 超时`))
      }, timeoutMs)
      this.pending.set(id, {
        resolve: (v) => {
          clearTimeout(timer)
          resolve(v)
        },
        reject: (e) => {
          clearTimeout(timer)
          reject(e)
        },
      })
      this.child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n')
    })
  }

  reply(id, result) {
    if (!this.child) return
    this.child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, result }) + '\n')
  }

  stop() {
    const child = this.child
    this.child = null
    this.ready = false
    if (!child) return
    // Windows 上 child.kill() 只杀 cmd.exe 那层壳，dsh 本体和它起的命令还在跑。
    // 所以整棵树一起收：taskkill /T /F。
    try {
      if (process.platform === 'win32' && child.pid) {
        spawn('taskkill', ['/pid', String(child.pid), '/T', '/F'], { stdio: 'ignore' })
      } else {
        child.kill('SIGKILL')
      }
    } catch {
      try {
        child.kill()
      } catch {
        /* 已经走了 */
      }
    }
  }
}

/**
 * 挂到现有的 http server 上。
 *
 * @param {(req,res)=>boolean} routeMount 由 server.mjs 提供的挂载助手
 */
export function createDshBridge({ dshBin, patchPath, root, model, env, log }) {
  // 一件「小事」该有的时间预算。手机/网页上叫停必须真的停。
  const MAX_TOOL_CALLS = 12
  const TASK_BUDGET_MS = 4 * 60_000
  const HARD_CANCEL_MS = 20_000
  // 收工后留几秒让它把话说完，然后连子进程一起收掉
  const REAP_DELAY_MS = 8_000

  const state = {
    autoApprove: false,
    seq: 0,
    events: [],
    tasks: new Map(), // taskId -> {taskId, sessionId, prompt, startedAt, live, stopReason}
    current: null,
    busy: false,
    pendingPermissions: new Map(),
    lastError: '',
    ready: false,
  }

  // 启动参数里的默认路线；每来一个任务都可以用请求里带的 provider 覆盖。
  // 这样主人不用为了「手机指挥电脑」去电脑上配一堆环境变量：
  // 手机把自己的 baseUrl / key / model 一起递过来就行。
  let provider = null // { baseUrl, apiKey, model }

  function providerEnv() {
    if (!provider) return {}
    const out = {}
    if (provider.apiKey) out.FEIYU_DSH_API_KEY = provider.apiKey
    if (provider.baseUrl) out.FEIYU_DSH_BASE_URL = provider.baseUrl
    if (provider.model) out.FEIYU_DSH_MODEL_NAME = provider.model
    return out
  }

  function modelValue() {
    if (provider?.model) return JSON.stringify(['custom', provider.model])
    return model || ''
  }

  const client = new AcpClient({
    dshBin,
    patchArgs: patchPath ? ['--patch', patchPath] : [],
    spawnCwd: root,
    env,
    log,
  })

  /** 换了网关就重启子进程（env 只在 spawn 时生效），并把旧会话放下。 */
  function applyProvider(next) {
    if (!next) return false
    const key = JSON.stringify([next.baseUrl || '', next.apiKey ? 'k' : '', next.model || ''])
    const before = provider
      ? JSON.stringify([provider.baseUrl || '', provider.apiKey ? 'k' : '', provider.model || ''])
      : ''
    if (key === before) return false
    if (state.busy) return false // 正在干就先不换，下一单再说
    provider = next
    client.stop()
    state.ready = false
    client.opts.env = { ...env, ...providerEnv() }
    push('note', {
      text: `这条线的模型换成 ${next.model || '默认'}（走 ${next.baseUrl || '默认地址'}）`,
    })
    return true
  }

  function push(kind, data = {}) {
    const ev = { seq: ++state.seq, at: new Date().toISOString(), kind, ...data }
    state.events.push(ev)
    if (state.events.length > MAX_EVENTS) state.events.splice(0, state.events.length - MAX_EVENTS)
    return ev
  }

  function fail(message) {
    state.lastError = message
    state.busy = false
    push('error', { text: message })
    const task = state.current
    if (task) task.live = false
  }

  client.onExit = (code) => {
    if (!state.busy) return
    if (pendingCancel) {
      pendingCancel = false
      const task = state.current
      if (task) {
        task.live = false
        task.stopped = true
      }
      push('note', { text: '这一单被我停了。' })
      state.busy = false
      return
    }
    fail(`dsh 中途退出了（code ${code}）。任务没跑完。`)
  }

  client.onNotification = (msg) => {
    const params = msg.params || {}
    if (msg.method === 'session/update') {
      const u = params.update || {}
      switch (u.sessionUpdate) {
        case 'agent_message_chunk':
          push('text', { text: u.content?.text || '', messageId: u.messageId })
          break
        case 'agent_thought_chunk':
          push('thought', { text: u.content?.text || '', messageId: u.messageId })
          break
        case 'tool_call': {
          const task = state.current
          if (task) {
            task.toolCalls = (task.toolCalls || 0) + 1
            if (task.toolCalls > MAX_TOOL_CALLS && !task.overToolRun) {
              task.overToolRun = true
              push('note', {
                text: `它已经动了 ${task.toolCalls} 次手了，超过我给的 ${MAX_TOOL_CALLS} 次上限，掐了。`,
              })
              cancel()
            }
          }
          push('tool', {
            toolId: u.toolCallId,
            title: u.title || '',
            toolKind: u.kind || '',
            status: u.status || 'in_progress',
            input: u.rawInput ?? null,
          })
          break
        }
        case 'tool_call_update':
          push('tool_done', {
            toolId: u.toolCallId,
            status: u.status || 'completed',
            text: (u.content || [])
              .map((c) => c?.content?.text)
              .filter(Boolean)
              .join('\n')
              .slice(0, 4000),
          })
          break
        case 'usage_update':
          push('usage', { used: u.used, size: u.size })
          break
        case 'plan':
          push('plan', { plan: u.entries || u.plan || [] })
          break
        case 'config_option_update':
          push('config', { options: u.configOptions || [] })
          break
        default:
          push('other', { update: u.sessionUpdate || '' })
      }
      return
    }
    if (msg.method === 'session/request_permission') {
      const options = params.options || []
      const record = {
        requestId: msg.id,
        taskId: state.current?.taskId || '',
        title: params.toolCall?.title || '要动一下手',
        detail: params.toolCall?.rawInput ? JSON.stringify(params.toolCall.rawInput).slice(0, 800) : '',
        options: options.map((o) => ({ optionId: o.optionId, name: o.name || '', kind: o.kind || '' })),
        at: Date.now(),
      }
      if (state.autoApprove) {
        const allow = options.find((o) => /allow/.test(o.kind || '')) || options[0]
        client.reply(msg.id, { outcome: { outcome: 'selected', optionId: allow?.optionId } })
        push('permission_answer', { requestId: msg.id, optionId: allow?.optionId || '', name: allow?.name || '' })
        return
      }
      state.pendingPermissions.set(msg.id, record)
      push('permission', record)
      // 主人一直不理就按拒绝走，别把 dsh 挂死在那儿
      setTimeout(() => {
        if (!state.pendingPermissions.has(msg.id)) return
        state.pendingPermissions.delete(msg.id)
        const reject = options.find((o) => /reject/.test(o.kind || ''))
        client.reply(msg.id, {
          outcome: { outcome: 'selected', optionId: reject?.optionId || options[0]?.optionId },
        })
        push('permission_timeout', { requestId: msg.id })
      }, PERMISSION_TIMEOUT_MS).unref?.()
    }
  }

  let reapTimer = null
  // 这次收场是叫停引起的：别把「退出了」当成错误去吓主人
  let pendingCancel = false

  /** 一单干完就把子进程收掉，别让它把后台任务继续挂着。 */
  function scheduleReap() {
    if (reapTimer) clearTimeout(reapTimer)
    reapTimer = setTimeout(() => {
      reapTimer = null
      if (state.busy || !client.child) return
      client.stop()
      state.ready = false
      push('note', { text: '这一单收工，我把它连后台进程一起收了。' })
    }, REAP_DELAY_MS)
    reapTimer.unref?.()
  }

  async function ensureReady() {
    if (state.ready && state.busy) return
    if (!state.ready && !client.child) {
      push('booting', { text: '正在唤醒电脑上的 DSH…' })
      client.start()
      const info = await client.request('initialize', {
        protocolVersion: 1,
        clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false },
      }, 90_000)
      state.ready = true
      state.lastError = ''
      push('ready', { agent: info?.agentInfo?.name || 'dsh', version: info?.agentInfo?.version || '' })
    }
  }

  async function startTask(prompt, opts = {}) {
    if (opts.provider) applyProvider(opts.provider)
    if (state.busy) throw Object.assign(new Error('上一件事还没干完'), { code: 'busy' })
    const workdir = resolveWorkdir(opts.cwd)
    state.busy = true
    const task = {
      taskId: `t${Date.now().toString(36)}`,
      budgetMs: Math.max(30_000, Number(opts.budgetMs) || TASK_BUDGET_MS),
      timedOut: false,
      prompt,
      cwd: workdir,
      startedAt: new Date().toISOString(),
      live: true,
      stopReason: '',
    }
    state.current = task
    state.tasks.set(task.taskId, task)
    push('task', { taskId: task.taskId, prompt, cwd: workdir })

    // 一轮任务 = 一个会话；失败就如实报，别装作跑过
    ;(async () => {
      try {
        await ensureReady()
        const session = await client.request('session/new', { cwd: workdir, mcpServers: [] }, 120_000)
        task.sessionId = session.sessionId
        push('session', { taskId: task.taskId, sessionId: session.sessionId, configOptions: session.configOptions || [] })
        const wantedModel = modelValue()
        if (wantedModel) {
          try {
            await client.request('session/set_config_option', {
              sessionId: session.sessionId,
              configId: 'model',
              value: wantedModel,
            }, 30_000)
          } catch (e) {
            push('note', { text: `模型没切成 ${wantedModel}，用默认的继续（${e.message}）` })
          }
        }
        // 上限：主人只是让它跑一件小事，不该占着一台电脑半小时。
        const budgetMs = Math.max(30_000, Number(opts.budgetMs) || TASK_BUDGET_MS)
        let fired = false
        const watchdog = setTimeout(() => {
          fired = true
          task.timedOut = true
          push('note', { text: `到 ${Math.round(budgetMs / 60000)} 分钟了，我给它踩了刹车` })
          cancel()
        }, budgetMs)
        watchdog.unref?.()
        let result
        try {
          result = await client.request('session/prompt', {
            sessionId: session.sessionId,
            prompt: [{ type: 'text', text: prompt }],
          }, budgetMs + 60_000)
        } finally {
          clearTimeout(watchdog)
        }
        if (fired) {
          task.timedOut = true
          task.live = false
          push('done', { taskId: task.taskId, stopReason: 'timeout' })
          return
        }
        task.stopReason = result?.stopReason || 'end_turn'
        task.live = false
        push('done', { taskId: task.taskId, stopReason: task.stopReason })
      } catch (e) {
        task.live = false
        // 是我们自己踩的刹车：别把「退出了」当失败报给主人看
        if (task.timedOut || task.stopped) {
          push('done', { taskId: task.taskId, stopReason: 'timeout' })
        } else {
          fail(e.message || String(e))
        }
      } finally {
        state.busy = false
        scheduleReap()
      }
    })()

    return task
  }

  function resolveWorkdir(requested) {
    const base = root
    if (!requested) return base
    const abs = path.isAbsolute(requested) ? requested : path.join(base, requested)
    const normalized = path.resolve(abs)
    const baseResolved = path.resolve(base)
    if (normalized !== baseResolved && !normalized.startsWith(baseResolved + path.sep)) {
      throw Object.assign(new Error(`不允许跑到 ${normalized} 去，只在这个目录里面：${baseResolved}`), {
        code: 'cwd',
      })
    }
    if (!fs.existsSync(normalized)) throw Object.assign(new Error(`目录不存在：${normalized}`), { code: 'cwd' })
    return normalized
  }

  /**
   * 叫停。dsh 的 ACP 没有 session/cancel（实测回 "Method not found"），
   * 所以只有一条路真的有效：把子进程树掐掉。掐掉之后那一单的 prompt 请求会
   * 以「退出了」结束，正好收场。
   */
  function cancel() {
    const task = state.current
    if (!task) return { cancelled: false }
    client.stop()
    state.ready = false
    pendingCancel = true
    push('note', { text: '已经叫停，进程一并收掉了。' })
    return { cancelled: true, taskId: task.taskId }
  }

  function answer(requestId, optionId) {
    const record = state.pendingPermissions.get(Number(requestId))
    if (!record) return { ok: false, reason: '这个审批已经过期了' }
    const pick =
      record.options.find((o) => o.optionId === optionId) ||
      (optionId === 'allow' ? record.options.find((o) => /allow/.test(o.kind)) : null) ||
      (optionId === 'reject' ? record.options.find((o) => /reject/.test(o.kind)) : null)
    if (!pick) return { ok: false, reason: '没有这个选项' }
    state.pendingPermissions.delete(Number(requestId))
    client.reply(record.requestId, { outcome: { outcome: 'selected', optionId: pick.optionId } })
    push('permission_answer', { requestId: Number(requestId), optionId: pick.optionId, name: pick.name })
    return { ok: true }
  }

  return {
    state,
    client,
    routes: {
      '/dsh/state': {
        GET: (ctx) =>
          ctx.json({
            ready: state.ready,
            busy: state.busy,
            cursor: state.seq,
            root,
            model: modelValue(),
            lastError: state.lastError,
            current: state.current
              ? { taskId: state.current.taskId, prompt: state.current.prompt, startedAt: state.current.startedAt }
              : null,
            pending: [...state.pendingPermissions.values()].map(({ requestId, title }) => ({ requestId, title })),
          }),
      },
      '/dsh/task': {
        POST: async (ctx) => {
          const prompt = String(ctx.body?.prompt || '').trim()
          if (!prompt) return ctx.json({ error: '没写要干什么' }, 400)
          try {
            const rawProvider = ctx.body?.provider
            const provider = rawProvider && typeof rawProvider === 'object'
              ? {
                  baseUrl: String(rawProvider.baseUrl || '').trim(),
                  apiKey: String(rawProvider.apiKey || '').trim(),
                  model: String(rawProvider.model || '').trim(),
                }
              : null
            const task = await startTask(prompt, {
              cwd: ctx.body?.cwd,
              provider,
              budgetMs: ctx.body?.budgetMs,
            })
            ctx.json({ taskId: task.taskId, cwd: task.cwd, seq: state.seq })
          } catch (e) {
            ctx.json({ error: e.message, code: e.code || '' }, e.code === 'busy' ? 409 : 400)
          }
        },
      },
      '/dsh/events': {
        GET: (ctx) => {
          const since = Number(ctx.url.searchParams.get('since') || 0)
          ctx.json({
            cursor: state.seq,
            busy: state.busy,
            ready: state.ready,
            events: state.events.filter((e) => e.seq > since),
          })
        },
      },
      '/dsh/auto': {
        POST: (ctx) => {
          state.autoApprove = ctx.body?.allow === true
          ctx.json({ ok: true, autoApprove: state.autoApprove })
        },
      },
      '/dsh/answer': {
        POST: (ctx) => {
          const result = answer(ctx.body?.requestId, String(ctx.body?.optionId || ''))
          ctx.json(result, result.ok ? 200 : 400)
        },
      },
      '/dsh/cancel': {
        POST: (ctx) => ctx.json(cancel()),
      },
    },
  }
}
