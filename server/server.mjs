// Local dev server: serves the Flutter web build and reverse-proxies /v1/* to the
// AI gateway, so the page and the API share one origin (no CORS, no preflight).
import http from 'node:http'
import https from 'node:https'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { spawn, execFileSync } from 'node:child_process'
import { createDshBridge } from './dsh.mjs'
import { fileURLToPath } from 'node:url'

const here = path.dirname(fileURLToPath(import.meta.url))
const WEB_ROOT = process.env.WEB_ROOT || path.join(here, '..', 'build', 'web')
const PORT = Number(process.env.PORT || 8090)
const UPSTREAM = new URL(process.env.UPSTREAM || 'https://agent.oasis.mountainxplorer.ai/ai-gateway/openai/v1/')

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.wasm': 'application/wasm',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.map': 'application/json',
  '.bin': 'application/octet-stream',
  '.dat': 'application/octet-stream',
}

function serveStatic(req, res) {
  let rel = decodeURIComponent((req.url || '/').split('?')[0])
  if (rel === '/' || rel === '') rel = '/index.html'
  const file = path.join(WEB_ROOT, rel)
  if (!file.startsWith(WEB_ROOT)) {
    res.writeHead(403).end('forbidden')
    return
  }
  fs.stat(file, (err, st) => {
    if (err || !st.isFile()) {
      // SPA fallback
      const index = path.join(WEB_ROOT, 'index.html')
      fs.readFile(index, (e2, data) => {
        if (e2) return res.writeHead(404).end('not found')
        res.writeHead(200, { 'content-type': MIME['.html'], 'cache-control': 'no-cache' })
        res.end(data)
      })
      return
    }
    res.writeHead(200, {
      'content-type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream',
      'content-length': st.size,
      'cache-control': 'no-cache, no-store, must-revalidate',
    })
    fs.createReadStream(file).pipe(res)
  })
}

function proxyApi(req, res) {
  const suffix = (req.url || '').replace(/^\/v1\/?/, '')
  const target = new URL(suffix + (req.url.includes('?') ? req.url.slice(req.url.indexOf('?')) : ''), UPSTREAM)

  const headers = { ...req.headers, host: target.host }
  delete headers['accept-encoding'] // keep the upstream stream uncompressed for SSE

  const upstream = https.request(
    { hostname: target.hostname, port: 443, path: target.pathname + target.search, method: req.method, headers },
    (up) => {
      res.writeHead(up.statusCode || 502, up.headers)
      up.pipe(res)
    },
  )
  upstream.on('error', (e) => {
    if (!res.headersSent) res.writeHead(502, { 'content-type': 'application/json' })
    res.end(JSON.stringify({ error: { message: 'proxy error: ' + e.message } }))
  })
  req.pipe(upstream)
}

// Browsers cannot fetch arbitrary sites (CORS), so the model's fetch_url tool
// goes through this endpoint instead. Returns plain text, already stripped.
function fetchPage(req, res) {
  const u = new URL(req.url || '/', 'http://127.0.0.1')
  const target = u.searchParams.get('url') || ''
  if (!/^https?:\/\//i.test(target)) {
    res.writeHead(400, { 'content-type': 'application/json' })
    return res.end(JSON.stringify({ error: 'url must be http(s)' }))
  }
  const HTML_LIMIT = 8000
  const JSON_LIMIT = 512000
  const client = target.startsWith('https') ? https : http
  const request = client.get(
    target,
    // Let Node choose the address family (autoSelectFamily does happy-eyeballs).
    // Pinning family:4 broke hosts whose IPv4 path is blackholed while IPv6
    // works: www.v2ex.com/api hung for the full 20s that way, then answered in
    // ~270ms once the pin was removed.
    { headers: { 'user-agent': 'Mozilla/5.0 (compatible; feiyu/1.0)', accept: 'text/html,text/plain,*/*' }, timeout: 20000 },
    (up) => {
      if (up.statusCode && up.statusCode >= 300 && up.statusCode < 400 && up.headers.location) {
        up.resume()
        res.writeHead(302, { location: up.headers.location })
        return res.end()
      }
      // JSON feeds (HN / V2EX / GitHub) must pass through byte-for-byte: the
      // tag-strip pipeline turns them into invalid JSON. HTML/text keeps the
      // old strip + 8k path.
      const isJson = String(up.headers['content-type'] || '').toLowerCase().includes('json')
      const limit = isJson ? JSON_LIMIT : HTML_LIMIT
      const chunks = []
      let size = 0
      up.on('data', (c) => {
        if (size < limit) {
          chunks.push(c)
          size += c.length
        }
      })
      up.on('end', () => {
        const raw = Buffer.concat(chunks).toString('utf8')
        if (isJson) {
          res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
          res.end(raw.slice(0, JSON_LIMIT))
          return
        }
        const text = raw
          .replace(/<script[\s\S]*?<\/script>/gi, ' ')
          .replace(/<style[\s\S]*?<\/style>/gi, ' ')
          .replace(/<head[\s\S]*?<\/head>/gi, ' ')
          .replace(/<[^>]+>/g, ' ')
          .replace(/&nbsp;/g, ' ')
          .replace(/&lt;/g, '<')
          .replace(/&gt;/g, '>')
          .replace(/&amp;/g, '&')
          .replace(/\s+/g, ' ')
          .trim()
          .slice(0, HTML_LIMIT)
        res.writeHead(200, { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store' })
        res.end(text)
      })
    },
  )
  request.on('timeout', () => request.destroy(new Error('timeout')))
  request.on('error', (e) => {
    if (!res.headersSent) res.writeHead(502, { 'content-type': 'text/plain; charset=utf-8' })
    res.end('fetch error: ' + e.message)
  })
}

// ComfyUI lives on another port (e.g. 8188), so browsers block direct calls.
// This forwards /comfy/* to it, keeping the page same-origin.
const COMFY = process.env.FEIYU_COMFY || 'http://127.0.0.1:8188'

function proxyComfy(req, res) {
  const suffix = (req.url || '').replace(/^\/comfy/, '') || '/'
  let target
  try {
    target = new URL(suffix, COMFY)
  } catch (e) {
    res.writeHead(400).end('bad comfy url')
    return
  }
  const lib = target.protocol === 'https:' ? https : http
  const headers = { ...req.headers, host: target.host }
  delete headers['accept-encoding']
  // ComfyUI rejects cross-origin POSTs (403) when an Origin header is present,
  // so the proxy must look like a plain local client.
  delete headers['origin']
  delete headers['referer']
  delete headers['sec-fetch-site']
  delete headers['sec-fetch-mode']

  const upstream = lib.request(
    { hostname: target.hostname, port: target.port || 80, path: target.pathname + target.search, method: req.method, headers },
    (up) => {
      res.writeHead(up.statusCode || 502, up.headers)
      up.pipe(res)
    },
  )
  upstream.on('error', (e) => {
    if (!res.headersSent) res.writeHead(502, { 'content-type': 'text/plain; charset=utf-8' })
    res.end('comfy proxy error: ' + e.message)
  })
  req.pipe(upstream)
}

// ---------------------------------------------------------------------------
// ComfyUI lifecycle. The page (and the phone) can start/stop the engine on the
// desktop instead of walking over to run a .bat by hand. This only works when
// this server runs on the same machine as ComfyUI; override the defaults with
// COMFY_DIR / COMFY_START / COMFY_STOP when the install lives elsewhere.
const COMFY_PORT = Number(new URL(COMFY).port || 8188)
const COMFY_DIR = process.env.COMFY_DIR || path.join(os.homedir(), 'WorkSpace', 'sexy')
const COMFY_START = process.env.COMFY_START || path.join(COMFY_DIR, 'run_comfy_hidden.cmd')
const COMFY_STOP_FLAG = path.join(COMFY_DIR, 'stop.flag')

function comfyPing(timeout = 1500) {
  return new Promise((resolve) => {
    const req = http.get(
      { host: '127.0.0.1', port: COMFY_PORT, path: '/system_stats', timeout },
      (res) => {
        res.resume()
        resolve(res.statusCode === 200)
      },
    )
    req.on('timeout', () => {
      req.destroy()
      resolve(false)
    })
    req.on('error', () => resolve(false))
  })
}

function comfyListenerPids() {
  try {
    const out = execFileSync('netstat', ['-ano'], { encoding: 'utf8', windowsHide: true })
    const pids = new Set()
    for (const line of out.split(/\r?\n/)) {
      if (!new RegExp(`:${COMFY_PORT}(?!\\d)`).test(line)) continue
      if (!/LISTENING/i.test(line)) continue
      const parts = line.trim().split(/\s+/)
      const pid = parts[parts.length - 1]
      if (/^\d+$/.test(pid)) pids.add(pid)
    }
    return [...pids]
  } catch {
    return []
  }
}

async function comfyCtl(req, res, action) {
  const send = (code, body) => {
    res.writeHead(code, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
    res.end(JSON.stringify(body))
  }
  const running = await comfyPing()
  if (action === 'health') {
    return send(200, {
      running,
      port: COMFY_PORT,
      dir: COMFY_DIR,
      startable: fs.existsSync(COMFY_START),
    })
  }
  if (action === 'start') {
    if (running) return send(200, { running: true, started: false })
    if (!fs.existsSync(COMFY_START)) {
      return send(501, { running: false, started: false, error: `找不到启动脚本：${COMFY_START}` })
    }
    try {
      fs.rmSync(COMFY_STOP_FLAG, { force: true })
    } catch {}
    // Detached so the supervisor outlives this request and keeps ComfyUI alive.
    const child = spawn('cmd.exe', ['/c', COMFY_START], {
      cwd: COMFY_DIR,
      detached: true,
      stdio: 'ignore',
      windowsHide: true,
    })
    child.unref()
    return send(202, { running: false, started: true })
  }
  if (action === 'stop') {
    try {
      fs.writeFileSync(COMFY_STOP_FLAG, 'stop')
    } catch {}
    const pids = comfyListenerPids()
    for (const pid of pids) {
      try {
        execFileSync('taskkill', ['/PID', pid, '/T', '/F'], { stdio: 'ignore', windowsHide: true })
      } catch {}
    }
    // Same handshake as 停止大肥鱼.cmd: the flag tells the supervisor not to
    // relaunch, and it is cleared once the child has had time to exit.
    setTimeout(() => {
      try {
        fs.rmSync(COMFY_STOP_FLAG, { force: true })
      } catch {}
    }, 5000)
    return send(200, { running: false, stopped: pids.length > 0 })
  }
  return send(404, { error: 'unknown comfy action' })
}

function handleComfyCtl(req, res) {
  const action = (req.url || '').replace(/^\/comfyctl\/?/, '').split('?')[0]
  if (req.method === 'GET' && action === 'health') return comfyCtl(req, res, action)
  if (req.method === 'POST' && (action === 'start' || action === 'stop')) {
    return comfyCtl(req, res, action)
  }
  res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' }).end('unknown comfyctl action')
}

// 搜索：浏览器抓不了跨域的 RSS，所以由这台机器代抓、解析成 JSON。
// 和 lib/companion/search.dart 的解析口径保持一致（新闻 title 尾巴带「 - 来源」）。
function grabHtml(url, opts = {}, depth = 0) {
  const browser = opts.browser === true
  return new Promise((resolve) => {
    const client = url.startsWith('https') ? https : http
    const req = client.get(
      url,
      {
        headers: {
          'user-agent': browser
            ? 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36'
            : 'Mozilla/5.0 (compatible; feiyu/1.0)',
          accept: browser ? 'text/html,application/xhtml+xml,*/*' : 'application/rss+xml,text/xml,*/*',
          'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8',
        },
        timeout: 15000,
      },
      (up) => {
        // 必应会把 www 重定向到 cn.bing.com，不跟着走就什么都拿不到。
        if (up.statusCode >= 300 && up.statusCode < 400 && up.headers.location && depth < 3) {
          up.resume()
          const next = new URL(up.headers.location, url).toString()
          return resolve(grabHtml(next, opts, depth + 1))
        }
        if (up.statusCode !== 200) {
          up.resume()
          return resolve('')
        }
        const chunks = []
        let size = 0
        up.on('data', (c) => {
          if (size < 400000) {
            chunks.push(c)
            size += c.length
          }
        })
        up.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')))
      },
    )
    req.on('timeout', () => req.destroy(new Error('timeout')))
    req.on('error', () => resolve(''))
  })
}

/** RSS 那条线用的薄包装。 */
function grabXml(url) {
  return grabHtml(url, {})
}

function xmlText(raw) {
  let s = String(raw || '').trim()
  if (s.startsWith('<![CDATA[') && s.endsWith(']]>')) s = s.slice(9, -3)
  s = s.replace(/<[^>]*>/g, '')
  s = s.replace(/&#(x?[0-9a-fA-F]+);/g, (_, raw) => {
    const code = raw[0] === 'x' || raw[0] === 'X' ? parseInt(raw.slice(1), 16) : parseInt(raw, 10)
    return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : ' '
  })
  return s
    .replace(/&ensp;/g, ' ')
    .replace(/&emsp;/g, ' ')
    .replace(/&middot;/g, '·')
    .replace(/&#39;/g, "'")
    .replace(/&#8217;/g, '’')
    .replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/\s+/g, ' ')
    .trim()
}

function tagOf(block, name) {
  const start = block.indexOf('<' + name + '>')
  if (start < 0) return ''
  const end = block.indexOf('</' + name + '>', start)
  if (end < 0) return ''
  return block.slice(start + name.length + 2, end)
}

function itemsOf(xml) {
  const out = []
  let from = 0
  for (;;) {
    const start = xml.indexOf('<item>', from)
    if (start < 0) break
    let end = xml.indexOf('</item>', start)
    if (end < 0) end = xml.length
    out.push(xml.slice(start + 6, end))
    from = end
  }
  return out
}

function hostOf(url) {
  try {
    return new URL(url).host.replace(/^www\./, '')
  } catch {
    return ''
  }
}

function whenOf(pubDate) {
  const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec']
  const parts = String(pubDate || '').replace(/,/g, ' ').split(/\s+/)
  if (parts.length < 4) return ''
  const day = parseInt(parts[1], 10)
  const month = months.indexOf(String(parts[2] || '').toLowerCase()) + 1
  if (!day || month <= 0) return ''
  return String(month).padStart(2, '0') + '-' + String(day).padStart(2, '0')
}

function parseNews(xml, limit = 6) {
  const hits = []
  for (const block of itemsOf(xml)) {
    let title = xmlText(tagOf(block, 'title'))
    if (!title) continue
    let source = ''
    const dash = title.lastIndexOf(' - ')
    if (dash > 8) {
      source = title.slice(dash + 3).trim()
      title = title.slice(0, dash).trim()
    }
    const link = xmlText(tagOf(block, 'link'))
    const url = /^https?:\/\//.test(link) && !link.includes('news.google.com') ? link : ''
    if (!source) source = hostOf(url)
    hits.push({ title, source, url, when: whenOf(tagOf(block, 'pubDate')) })
    if (hits.length >= limit) break
  }
  return hits
}

function parseBingHtml(html, query, limit = 6) {
  if (!html) return []
  const tokens = String(query || '')
    .split(/[\s,，、]+/)
    .map((t) => t.trim().toLowerCase())
    .filter(Boolean)
  const hits = []
  const blocks = html.match(/<li class="b_algo"[\s\S]*?<\/li>/g) || []
  for (const block of blocks) {
    const head = block.match(/<h2[^>]*>\s*<a[^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/)
    if (!head) continue
    const url = head[1].replace(/&amp;/g, '&').trim()
    const title = xmlText(head[2])
    if (!title || !/^https?:\/\//.test(url)) continue
    if (tokens.length && !tokens.some((t) => title.toLowerCase().includes(t))) continue
    const para = block.match(/<p[^>]*>([\s\S]*?)<\/p>/)
    let snippet = para ? xmlText(para[1]) : ''
    if (snippet.length > 160) snippet = snippet.slice(0, 160) + '…'
    hits.push({ title, source: hostOf(url), url, when: '', snippet })
    if (hits.length >= limit) break
  }
  return hits
}

function parseWeb(xml, query, limit = 5) {
  const tokens = String(query || '')
    .split(/[\s,，、]+/)
    .map((t) => t.trim().toLowerCase())
    .filter(Boolean)
  const hits = []
  for (const block of itemsOf(xml)) {
    const title = xmlText(tagOf(block, 'title'))
    const link = xmlText(tagOf(block, 'link'))
    if (!title || !/^https?:\/\//.test(link)) continue
    // 必应中文爱塞泛结果（搜人给你「唐朝」「唐 EV」），关键词不在标题里的丢掉。
    if (tokens.length && !tokens.some((t) => title.toLowerCase().includes(t))) continue
    hits.push({ title, source: hostOf(link), url: link, when: '' })
    if (hits.length >= limit) break
  }
  return hits
}

async function searchWeb(req, res) {
  const u = new URL(req.url || '/', 'http://127.0.0.1')
  const q = (u.searchParams.get('q') || '').trim()
  if (!q) {
    res.writeHead(400, { 'content-type': 'application/json; charset=utf-8' })
    return res.end(JSON.stringify({ error: 'q required' }))
  }
  const enc = encodeURIComponent(q)
  const [newsXml, webHtml] = await Promise.all([
    grabXml(`https://news.google.com/rss/search?q=${enc}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans`),
    grabHtml(`https://cn.bing.com/search?q=${enc}&count=6&setlang=zh-CN`, { browser: true }),
  ])
  const news = parseNews(newsXml)
  const web = parseBingHtml(webHtml, q)
  const failed = []
  if (!newsXml) failed.push('Google News')
  if (!webHtml) failed.push('必应')
  res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
  res.end(JSON.stringify({ news, web, failed }))
}

// ---- 工具箱：手机上的她指挥电脑上的 DSH ----------------------------------
// 默认关着（FEIYU_TOOLBOX=1 才开），因为这条线能把命令跑在这台电脑上。
const TOOLBOX_ON = process.env.FEIYU_TOOLBOX === '1'
const TOOLBOX_TOKEN = (process.env.FEIYU_TOKEN || '').trim()
const DSH_ROOT = path.resolve(process.env.FEIYU_DSH_ROOT || path.join(here, '..', '..'))
const DSH_BIN = process.env.FEIYU_DSH_BIN || (process.platform === 'win32' ? 'dsh.cmd' : 'dsh')
const DSH_MODEL = process.env.FEIYU_DSH_MODEL || ''
const DSH_PATCH = process.env.FEIYU_DSH_PATCH || ''

/** 局域网也得有个门：带了 FEIYU_TOKEN 就要求同样的 x-feiyu-token。 */
function toolboxAllowed(req) {
  if (!TOOLBOX_ON) return false
  if (!TOOLBOX_TOKEN) return true // 只听回环的时候可以不设
  return (req.headers['x-feiyu-token'] || '') === TOOLBOX_TOKEN
}

function readBody(req) {
  return new Promise((resolve) => {
    let raw = ''
    req.on('data', (c) => {
      raw += c
      if (raw.length > 1_000_000) req.destroy()
    })
    req.on('end', () => {
      if (!raw) return resolve({})
      try {
        resolve(JSON.parse(raw))
      } catch {
        resolve({})
      }
    })
  })
}

let dshBridge = null
/** 懒建：第一次有工具箱请求才把 DSH 桥建起来（不启动 dsh 进程）。 */
function ensureDshBridge() {
  if (!dshBridge) {
    dshBridge = createDshBridge({
      dshBin: DSH_BIN,
      patchPath: DSH_PATCH,
      root: DSH_ROOT,
      model: DSH_MODEL,
      env: {},
      log: (line) => console.log(line),
    })
    console.log(`toolbox: DSH 桥已挂上，工作目录 ${DSH_ROOT}`)
  }
  return dshBridge
}

function handleToolbox(req, res) {
  const send = (data, status = 200) => {
    if (res.writableEnded) return
    res.writeHead(status, {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'access-control-allow-origin': '*',
      'access-control-allow-headers': 'content-type,x-feiyu-token',
    })
    res.end(JSON.stringify(data))
  }
  if ((req.method || 'GET').toUpperCase() === 'OPTIONS') {
    res.writeHead(204, {
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET,POST,OPTIONS',
      'access-control-allow-headers': 'content-type,x-feiyu-token',
    })
    return res.end()
  }
  if (!toolboxAllowed(req)) {
    return send(
      { error: TOOLBOX_ON ? '口令不对' : '工具箱没开（启动时加 FEIYU_TOOLBOX=1）' },
      403,
    )
  }
  const sub = (req.url || '').replace(/^\/toolbox/, '').split('?')[0]
  const bridge = ensureDshBridge()
  const handler = bridge.routes[sub]?.[(req.method || 'GET').toUpperCase()]
  if (!handler) return send({ error: '没有这个工具', path: sub }, 404)
  readBody(req).then((body) => {
    const ctx = { req, res, json: send, body, url: new URL(req.url || '/', 'http://127.0.0.1') }
    Promise.resolve(handler(ctx)).catch((e) => send({ error: e.message || String(e) }, 500))
  })
}

const server = http.createServer((req, res) => {
  if ((req.url || '').startsWith('/toolbox/')) return handleToolbox(req, res)
  if ((req.url || '').startsWith('/v1/') || req.url === '/v1') return proxyApi(req, res)
  if ((req.url || '').startsWith('/comfyctl')) return handleComfyCtl(req, res)
  if ((req.url || '').startsWith('/comfy')) return proxyComfy(req, res)
  if ((req.url || '').startsWith('/search')) return searchWeb(req, res)
  if ((req.url || '').startsWith('/fetch')) return fetchPage(req, res)
  if (req.url === '/healthz') return res.writeHead(200).end('ok')
  return serveStatic(req, res)
})

const BIND_HOST = process.env.FEIYU_HOST || '127.0.0.1'
server.listen(PORT, BIND_HOST, () => {
  console.log(`feiyu web on http://${BIND_HOST}:${PORT}  (static: ${WEB_ROOT})`)
  console.log(`/v1/* -> ${UPSTREAM}`)
  if (TOOLBOX_ON) console.log(`/toolbox/dsh/* -> ${DSH_BIN} (root ${DSH_ROOT}${DSH_MODEL ? `, model ${DSH_MODEL}` : ''})`)
})
