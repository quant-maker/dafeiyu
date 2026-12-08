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

// 图片下载代理：/fetch 只回文本（8KB 截断），参考图得原样给字节。
// 网页版跨域取图会被 CORS 拦、画到 canvas 上还会污染，所以走这里。
const IMG_LIMIT = 8 * 1024 * 1024

function sniffImage(buf, upstreamType) {
  if (buf.length > 12) {
    if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47) return 'image/png'
    if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg'
    if (buf[0] === 0x47 && buf[1] === 0x49 && buf[2] === 0x46) return 'image/gif'
    if (buf[0] === 0x52 && buf[1] === 0x49 && buf[2] === 0x46 && buf[3] === 0x46) return 'image/webp'
  }
  return /^image\//i.test(upstreamType || '') ? upstreamType : ''
}

async function proxyImage(req, res) {
  const u = new URL(req.url || '/', 'http://127.0.0.1')
  const target = u.searchParams.get('url') || ''
  if (!/^https?:\/\//i.test(target)) {
    res.writeHead(400, { 'content-type': 'application/json' })
    return res.end(JSON.stringify({ error: 'url must be http(s)' }))
  }
  const failures = []
  for (const candidate of fetchAttempts(target)) {
    try {
      const up = await fetch(candidate, {
        redirect: 'follow',
        signal: AbortSignal.timeout(25000),
        headers: {
          'user-agent': 'Mozilla/5.0 (compatible; moss/1.0)',
          accept: 'image/avif,image/webp,image/png,image/jpeg,*/*',
        },
      })
      if (!up.ok) {
        failures.push(`${new URL(candidate).host}: HTTP ${up.status}`)
        continue
      }
      const buf = Buffer.from(await up.arrayBuffer())
      if (buf.length > IMG_LIMIT) {
        failures.push(`${new URL(candidate).host}: 图太大 (${buf.length}B)`)
        continue
      }
      const type = sniffImage(buf, up.headers.get('content-type'))
      if (!type) {
        failures.push(`${new URL(candidate).host}: 不是图片`)
        continue
      }
      res.writeHead(200, {
        'content-type': type,
        'content-length': buf.length,
        'cache-control': 'no-store',
        'access-control-allow-origin': '*',
      })
      return res.end(buf)
    } catch (e) {
      failures.push(`${new URL(candidate).host}: ${e.message}`)
    }
  }
  res.writeHead(502, { 'content-type': 'application/json' })
  res.end(JSON.stringify({ error: '图片取不到', attempts: failures }))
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

  // 一条路不通就换下一条。GitHub 在这边直连基本是不通的，但它自己的
  // raw / jsdelivr 通，allorigins 也能代抓——她不该试一次就回「打不开」。
  const attempts = fetchAttempts(target)
  ;(async () => {
    const failures = []
    for (const candidate of attempts) {
      try {
        const up = await fetch(candidate, {
          redirect: 'follow',
          signal: AbortSignal.timeout(20000),
          headers: { 'user-agent': 'Mozilla/5.0 (compatible; moss/1.0)', accept: 'text/html,text/plain,application/json,*/*' },
        })
        if (!up.ok) {
          failures.push(`${new URL(candidate).host}: HTTP ${up.status}`)
          continue
        }
        const isJson = String(up.headers.get('content-type') || '').toLowerCase().includes('json')
        const raw = isJson
          ? (await up.text()).slice(0, JSON_LIMIT)
          : (await up.text()).slice(0, 512000)
        const note = candidate === target ? '' : '（原地址取不到，换了条路）\n'
        if (isJson) {
          res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
          res.end(note + raw)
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
        res.end(note + text)
        return
      } catch (e) {
        failures.push(`${(() => { try { return new URL(candidate).host } catch { return candidate } })()}: ${e.message}`)
      }
    }
    res.writeHead(502, { 'content-type': 'text/plain; charset=utf-8' })
    res.end('fetch error: ' + failures.join('; '))
  })()
}

// 同一个页面的备选取法（顺序即优先级）。
function fetchAttempts(target) {
  const out = [target]
  const blob = /^https?:\/\/github\.com\/([^/]+)\/([^/]+)\/blob\/([^/]+)\/(.+)$/.exec(target)
  if (blob) {
    out.push(`https://raw.githubusercontent.com/${blob[1]}/${blob[2]}/${blob[3]}/${blob[4]}`)
    out.push(`https://cdn.jsdelivr.net/gh/${blob[1]}/${blob[2]}@${blob[3]}/${blob[4]}`)
  }
  const raw = /^https?:\/\/raw\.githubusercontent\.com\/([^/]+)\/([^/]+)\/([^/]+)\/(.+)$/.exec(target)
  if (raw) {
    out.push(`https://cdn.jsdelivr.net/gh/${raw[1]}/${raw[2]}@${raw[3]}/${raw[4]}`)
  }
  out.push(`https://api.allorigins.win/raw?url=${encodeURIComponent(target)}`)
  return out
}

// ComfyUI lives on another port (e.g. 8188), so browsers block direct calls.
// This forwards /comfy/* to it, keeping the page same-origin.
// 环境变量前缀从 FEIYU_ 改成了 MOSS_。老的启动脚本（.cmd / .ps1）还在
// 传 FEIYU_*，所以这里统一走一层：新名字优先，旧名字兜底。
const env = (name) => process.env[`MOSS_${name}`] ?? process.env[`FEIYU_${name}`]

const COMFY = env('COMFY') || 'http://127.0.0.1:8188'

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
            : 'Mozilla/5.0 (compatible; moss/1.0)',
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

// DuckDuckGo 的 html 版。链接是 `//duckduckgo.com/l/?uddg=<真地址>` 的壳，得拆开，
// 不然她 fetch_url 只会拿到 DDG 的跳转页。
function ddgUrl(href) {
  let raw = String(href || '').replace(/&amp;/g, '&').trim()
  if (raw.startsWith('//')) raw = 'https:' + raw
  try {
    const u = new URL(raw)
    const target = u.searchParams.get('uddg')
    if (target && /^https?:\/\//.test(target)) return target
  } catch (_) {}
  return raw
}

function parseDdgHtml(html, query, limit = 6) {
  if (!html) return []
  const tokens = String(query || '')
    .split(/[\s,，、]+/)
    .map((t) => t.trim().toLowerCase())
    .filter(Boolean)
  const hits = []
  const re = /<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/g
  let m
  while ((m = re.exec(html)) !== null) {
    const url = ddgUrl(m[1])
    const title = xmlText(m[2])
    if (!title || !/^https?:\/\//.test(url)) continue
    if (tokens.length && !tokens.some((t) => title.toLowerCase().includes(t))) continue
    const rest = html.slice(m.index + m[0].length)
    const snip = rest.match(/class="result__snippet"[^>]*>([\s\S]*?)<\/a>/)
    let snippet = snip ? xmlText(snip[1]) : ''
    if (snippet.length > 160) snippet = snippet.slice(0, 160) + '…'
    hits.push({ title, source: hostOf(url), url, when: '', snippet })
    if (hits.length >= limit) break
  }
  return hits
}

// 百度移动版（m.baidu.com）的服务端渲染结果。
// 真地址大多在 mu="http..." 上，链接壳是 /from=...&word=...；拿不到 mu 的跳过，
// 宁可少给几条，也不给她一个跳转壳。
function parseBaiduHtml(html, query, limit = 6) {
  if (!html) return []
  if (/百度安全验证|网络不给力/.test(html)) return []
  const tokens = String(query || '')
    .split(/[\s,，、]+/)
    .map((t) => t.trim().toLowerCase())
    .filter(Boolean)
  const hits = []
  const blocks = html.match(/<div[^>]*class="c-container[^"]*"[\s\S]*?(?=<div[^>]*class="c-container|$)/g) || []
  for (const block of blocks) {
    const mu = block.match(/mu="(https?:\/\/[^"]+)"/)
    const head = block.match(/<[^>]*class="c-title[^"]*"[^>]*>([\s\S]*?)<\/(?:div|a)>/)
    const title = head ? xmlText(head[1]) : ''
    const url = mu ? mu[1].replace(/&amp;/g, '&') : ''
    if (!title || !/^https?:\/\//.test(url)) continue
    if (tokens.length && !tokens.some((t) => title.toLowerCase().includes(t))) continue
    const abs = block.match(/class="c-abstract[^"]*"[^>]*>([\s\S]*?)<\/div>/)
    let snippet = abs ? xmlText(abs[1]) : ''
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

// 每个引擎的「耐心」不一样，这是实测量的，不是拍的：
//   DuckDuckGo 被挡后约 45 秒就恢复（连测 45/60/90 秒都是 200 十连条）
//   百度 现在这个出口基本是常驻「安全验证」，给它长一点的冷却，别老去撞
//   必应 无限 301，短期不会好，给最长的冷却
// 一刀切十分钟是 v0.22 的错误：一次搜索之后她十分钟内的所有搜索都会是空的。
// 冷却不拍固定值：同一个引擎连着失败就翻倍（45s→90s→3min→6min→10min），
// 成功一次就清零。实测 DDG 的窗口很不稳（有时 45 秒就回来，有时两分钟还在 202），
// 所以让它自己学着退，而不是我猜一个数。
const ENGINE_COOLDOWN_MS = {
  duckduckgo: 45 * 1000,
  baidu: 30 * 60 * 1000,
  bing: 60 * 60 * 1000,
}
const ENGINE_COOLDOWN_CAP_MS = {
  duckduckgo: 10 * 60 * 1000,
  baidu: 30 * 60 * 1000,
  bing: 60 * 60 * 1000,
}
const engineStrikes = new Map()
const ENGINE_LABEL = { duckduckgo: 'DuckDuckGo', baidu: '百度', bing: '必应' }
const engineBlockedUntil = new Map()

function engineCooling(name) {
  const until = engineBlockedUntil.get(name) || 0
  return Date.now() < until
}

function coolEngine(name) {
  const strikes = (engineStrikes.get(name) || 0) + 1
  engineStrikes.set(name, strikes)
  const base = ENGINE_COOLDOWN_MS[name] || 60_000
  const cap = ENGINE_COOLDOWN_CAP_MS[name] || 10 * 60 * 1000
  const wait = Math.min(base * Math.pow(2, strikes - 1), cap)
  engineBlockedUntil.set(name, Date.now() + wait)
}

function engineWorked(name) {
  engineStrikes.delete(name)
  engineBlockedUntil.delete(name)
}

/** 还要等多少秒（向上取整），没在冷却就是 0。 */
function coolRemaining(name) {
  return Math.max(0, Math.ceil(((engineBlockedUntil.get(name) || 0) - Date.now()) / 1000))
}

// 搜索后端：和 App 里的 provider 一一对应。
//
// 参考 DSH：`web_search` 工具只调 ctx.web.search()，具体哪家是可换的 provider。
// 这里的 key 从 X-Search-Key 头来，provider 从 X-Search-Provider 来；
// 没 key 或 provider=free 就走下面抓页面的那串。
const PROVIDERS = {
  tavily: {
    url: 'https://api.tavily.com/search',
    body: (q) => ({ query: q, max_results: 8, search_depth: 'basic', include_answer: false }),
    headers: (k) => ({ authorization: `Bearer ${k}` }),
    rows: (d) => (Array.isArray(d?.results) ? d.results : []),
    urlOf: (r) => r?.url, titleOf: (r) => r?.title, snippetOf: (r) => r?.content,
  },
  exa: {
    url: 'https://api.exa.ai/search',
    body: (q) => ({ query: q, numResults: 8, type: 'auto' }),
    headers: (k) => ({ authorization: `Bearer ${k}` }),
    rows: (d) => (Array.isArray(d?.results) ? d.results : []),
    urlOf: (r) => r?.url, titleOf: (r) => r?.title, snippetOf: (r) => r?.text,
  },
  brave: {
    url: 'https://api.search.brave.com/res/v1/web/search',
    method: 'GET',
    query: (q) => `?q=${encodeURIComponent(q)}&count=8`,
    headers: (k) => ({ 'x-subscription-token': k, accept: 'application/json' }),
    rows: (d) => (Array.isArray(d?.web?.results) ? d.web.results : []),
    urlOf: (r) => r?.url, titleOf: (r) => r?.title, snippetOf: (r) => r?.description,
  },
  serper: {
    url: 'https://google.serper.dev/search',
    body: (q) => ({ q, num: 8 }),
    headers: (k) => ({ authorization: `Bearer ${k}` }),
    rows: (d) => (Array.isArray(d?.organic) ? d.organic : []),
    urlOf: (r) => r?.link, titleOf: (r) => r?.title, snippetOf: (r) => r?.snippet,
  },
}

async function providerSearch(provider, key, q) {
  const spec = PROVIDERS[provider]
  if (!spec || !key) return null
  const method = spec.method || 'POST'
  const url = spec.url + (method === 'GET' ? (spec.query ? spec.query(q) : '') : '')
  const res = await fetch(url, {
    method,
    headers: { 'content-type': 'application/json', ...spec.headers(key) },
    body: method === 'GET' ? undefined : JSON.stringify(spec.body(q)),
    signal: AbortSignal.timeout(30_000),
  })
  if (!res.ok) return null
  const data = await res.json().catch(() => null)
  const list = spec.rows(data)
  return list
    .filter((r) => r && spec.titleOf(r) && /^https?:\/\//.test(String(spec.urlOf(r) || '')))
    .slice(0, 8)
    .map((r) => {
      let snippet = String(spec.snippetOf(r) || '').trim()
      if (snippet.length > 160) snippet = snippet.slice(0, 160) + '…'
      return {
        title: String(spec.titleOf(r)),
        source: hostOf(String(spec.urlOf(r))),
        url: String(spec.urlOf(r)),
        when: '',
        snippet,
      }
    })
}

// 免 key 的第一方搜索接口：Tavily / Exa / TinyFish 的 keyless 模式。
// 出处：lovehin/dsh-websearch-keyless（OpenCode 的 WebSearch 也是这么接的）。
// 实测 2026-12-03 三家都通，1.5~2.2 秒，比抓结果页干净，也不怕改版。
const KEYLESS = [
  {
    id: 'tavily-keyless',
    url: 'https://api.tavily.com/search',
    headers: { 'x-tavily-access-mode': 'keyless', 'x-client-name': 'opencode2' },
    body: (q) => ({ query: q, search_depth: 'basic', chunks_per_source: 3, max_results: 8 }),
    hits: (text) => {
      const d = JSON.parse(text)
      const rows = Array.isArray(d?.results) ? d.results : []
      return rows.map((r) => ({ url: r?.url, title: r?.title, snippet: r?.content }))
    },
  },
  {
    id: 'exa-keyless',
    url: 'https://mcp.exa.ai/mcp',
    headers: { accept: 'application/json, text/event-stream' },
    body: (q) => ({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/call',
      params: { name: 'web_search_exa', arguments: { query: q, numResults: 8 } },
    }),
    hits: (text) => {
      const payload = mcpText(parseMcp(text))
      if (!payload) return []
      return payload
        .split(/\r?\n\r?\n---\r?\n\r?\n/)
        .map((block) => {
          const url = /^URL:\s*(.+)$/m.exec(block)?.[1]
          const title = /^Title:\s*(.+)$/m.exec(block)?.[1]
          const snippet = /^(?:Highlights|Text):\s*\n?([\s\S]*)$/m.exec(block)?.[1]
          return { url, title, snippet }
        })
    },
  },
  {
    id: 'tinyfish-keyless',
    url: 'https://agent.tinyfish.ai/mcp',
    headers: { accept: 'application/json, text/event-stream', 'x-tinyfish-access-mode': 'keyless' },
    body: (q) => ({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/call',
      params: { name: 'search', arguments: { query: q } },
    }),
    hits: (text) => {
      const payload = mcpText(parseMcp(text))
      if (!payload) return []
      const d = JSON.parse(payload)
      const rows = Array.isArray(d?.results) ? d.results : []
      return rows.map((r) => ({ url: r?.url, title: r?.title, snippet: r?.snippet }))
    },
  },
]

// MCP 回包可能是纯 JSON，也可能是 SSE（event: message + data: {...}）
function parseMcp(text) {
  const trimmed = String(text || '').trim()
  if (trimmed.startsWith('{')) {
    try {
      const direct = JSON.parse(trimmed)
      if (direct && (direct.result !== undefined || direct.error !== undefined)) return direct
    } catch {
      /* 继续按 SSE 找 */
    }
  }
  for (const line of trimmed.split(/\r?\n/)) {
    const t = line.trim()
    if (!t.startsWith('data:')) continue
    const data = t.slice(5).trim()
    if (!data || data === '[DONE]') continue
    try {
      const parsed = JSON.parse(data)
      if (parsed && (parsed.result !== undefined || parsed.error !== undefined)) return parsed
    } catch {
      /* 半截帧，跳过 */
    }
  }
  return null
}

function mcpText(payload) {
  if (!payload || payload.error !== undefined) return ''
  const content = payload?.result?.content
  if (!Array.isArray(content)) return ''
  const block = content.find((c) => c && c.type === 'text' && typeof c.text === 'string')
  return block ? block.text : ''
}

async function keylessSearch(q) {
  for (const backend of KEYLESS) {
    try {
      const res = await fetch(backend.url, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'user-agent': 'opencode/1.0',
          ...backend.headers,
        },
        body: JSON.stringify(backend.body(q)),
        signal: AbortSignal.timeout(12_000),
      })
      if (!res.ok) continue
      const text = await res.text()
      const rows = backend.hits(text)
      const hits = rows
        .filter((r) => r && r.title && /^https?:\/\//.test(String(r.url || '')))
        .slice(0, 8)
        .map((r) => {
          let snippet = String(r.snippet || '').replace(/\s+/g, ' ').trim()
          if (snippet.length > 200) snippet = snippet.slice(0, 200) + '…'
          return {
            title: String(r.title),
            source: hostOf(String(r.url)),
            url: String(r.url),
            when: '',
            snippet,
          }
        })
      if (hits.length) return { via: backend.id, hits }
    } catch {
      /* 这家不通就换下一家 */
    }
  }
  return null
}

// 搜过的先记十分钟：这网络里每家的额度就那么点，同一句话问两遍不该再撞一次。
const searchCache = new Map()
const SEARCH_CACHE_MS = 10 * 60 * 1000

async function searchWeb(req, res) {
  const u = new URL(req.url || '/', 'http://127.0.0.1')
  const q = (u.searchParams.get('q') || '').trim()
  if (!q) {
    res.writeHead(400, { 'content-type': 'application/json; charset=utf-8' })
    return res.end(JSON.stringify({ error: 'q required' }))
  }
  const enc = encodeURIComponent(q)
  // 主人填了搜索 key 就走 API：这条路不受本机出口被限流的影响。
  const userKey = String(req.headers['x-search-key'] || env('SEARCH_KEY') || '').trim()
  const provider = String(req.headers['x-search-provider'] || env('SEARCH_PROVIDER') || 'free').trim()
  const cached = searchCache.get(q)
  if (cached && Date.now() - cached.at < SEARCH_CACHE_MS) {
    res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
    return res.end(JSON.stringify({ ...cached.payload, cached: true }))
  }
  if (userKey && provider && provider !== 'free') {
    const fromApi = await providerSearch(provider, userKey, q).catch(() => null)
    if (fromApi && fromApi.length) {
      const newsXml = await grabXml(
        `https://news.google.com/rss/search?q=${enc}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans`,
      )
      const payload = { news: parseNews(newsXml), web: fromApi, failed: [], via: provider }
      searchCache.set(q, { at: Date.now(), payload })
      res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
      return res.end(JSON.stringify(payload))
    }
    // key 不通就继续走抓取，别因为一个坏 key 整条路都不通
  }

  const keyless = await keylessSearch(q).catch(() => null)
  if (keyless && keyless.hits.length) {
    const newsXml = await grabXml(
      `https://news.google.com/rss/search?q=${enc}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans`,
    )
    const payload = { news: parseNews(newsXml), web: keyless.hits, failed: [], via: keyless.via }
    searchCache.set(q, { at: Date.now(), payload })
    res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
    return res.end(JSON.stringify(payload))
  }

  const newsXml = await grabXml(
    `https://news.google.com/rss/search?q=${enc}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans`,
  )
  const news = parseNews(newsXml)
  const failed = []
  const cooling = []
  let phraseHit = false
  if (!newsXml) failed.push('Google News')

  // 网页那一路：DDG 最好但只给一次，百度次之，必应现在已经从这边跳不回来了。
  let web = []
  if (!engineCooling('duckduckgo')) {
    const ddgHtml = await grabHtml(
      `https://html.duckduckgo.com/html/?q=${enc}&kl=cn-zh`,
      { browser: true },
    )
    web = parseDdgHtml(ddgHtml, q)
    if (!web.length) {
      coolEngine('duckduckgo')
      failed.push('DuckDuckGo')
    }
  } else {
    cooling.push({ engine: ENGINE_LABEL.duckduckgo, retryInSec: coolRemaining('duckduckgo') })
  }
  if (!web.length && !engineCooling('baidu')) {
    const baiduHtml = await grabHtml(`https://m.baidu.com/s?word=${enc}`, { browser: true })
    web = parseBaiduHtml(baiduHtml, q)
    if (!web.length) {
      coolEngine('baidu')
      failed.push('百度（安全验证）')
    }
  } else if (!web.length && engineCooling('baidu')) {
    cooling.push({ engine: ENGINE_LABEL.baidu, retryInSec: coolRemaining('baidu') })
  }
  if (!web.length && !engineCooling('bing')) {
    const bingHtml = await grabHtml(
      `https://cn.bing.com/search?q=${enc}&count=6&setlang=zh-CN`,
      { browser: true },
    )
    web = parseBingHtml(bingHtml, q)
    if (!web.length) {
      coolEngine('bing')
      failed.push('必应（一直 301，这会儿是真进不去）')
    }
  } else if (!web.length && engineCooling('bing')) {
    cooling.push({ engine: ENGINE_LABEL.bing, retryInSec: coolRemaining('bing') })
  }
  // 网页线断了也别空手：Google News RSS 支持引号短语，那个帖子的原话往往能对上。
  // 实测：「算力信用次贷」→ 华尔街见闻《最黑暗处最光明》《何处是底》，正是要找的那类文章。
  if (!web.length && news.length === 0) {
    const phrase = q.includes('"') ? q : `"${q}"`
    const phraseXml = await grabXml(
      `https://news.google.com/rss/search?q=${encodeURIComponent(phrase)}&hl=zh-CN&gl=CN&ceid=CN:zh-Hans`,
    )
    const extra = parseNews(phraseXml)
    const seenTitles = new Set(news.map((n) => n.title))
    for (const n of extra) {
      if (!seenTitles.has(n.title)) {
        seenTitles.add(n.title)
        news.push(n)
      }
    }
    if (extra.length) phraseHit = true
  }

  if (!web.length && cooling.length && cooling.every((c) => c.retryInSec > 0)) {
    const soonest = cooling
      .filter((c) => /DuckDuckGo/.test(c.engine) && c.retryInSec <= 60)
      .sort((a, b) => a.retryInSec - b.retryInSec)[0]
    if (soonest) {
      const ddgHtml = await grabHtml(
        `https://html.duckduckgo.com/html/?q=${enc}&kl=cn-zh`,
        { browser: true },
      )
      web = parseDdgHtml(ddgHtml, q)
      if (web.length) {
        engineWorked('duckduckgo')
        cooling.length = 0
      }
    }
  }
  const payload = { news, web, failed, cooling, phrase: phraseHit }
  if (news.length || web.length) searchCache.set(q, { at: Date.now(), payload })
  res.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
  res.end(JSON.stringify(payload))
}

// ---- 工具箱：手机上的她指挥电脑上的 DSH ----------------------------------
// 只监听回环时默认开（本地 web 就是这种情况，主人不该为了用一下还得记环境变量）；
// 一旦监听 0.0.0.0 / 局域网地址就默认关，因为那时它等于把命令执行暴露给同网段。
// 要强制关：MOSS_TOOLBOX=0。要强制开：MOSS_TOOLBOX=1。
const BIND_HOST_RAW = env('HOST') || '127.0.0.1'
const LOOPBACK_ONLY = BIND_HOST_RAW === '127.0.0.1' || BIND_HOST_RAW === 'localhost' || BIND_HOST_RAW === '::1'
const TOOLBOX_ENV = (env('TOOLBOX') || '').trim()
const TOOLBOX_ON = TOOLBOX_ENV === '1' || (TOOLBOX_ENV === '' && LOOPBACK_ONLY)
const TOOLBOX_TOKEN = (env('TOKEN') || '').trim()
const DSH_ROOT = path.resolve(env('DSH_ROOT') || path.join(here, '..', '..'))
const DSH_BIN = env('DSH_BIN') || (process.platform === 'win32' ? 'dsh.cmd' : 'dsh')
const DSH_MODEL = env('DSH_MODEL') || ''
// 相对路径要按「这个文件所在目录」解析：dsh 子进程的 cwd 是 DSH_ROOT，
// 相对路径会被它按自己那边解释，结果找不到 overlay（ENOENT）。
// 默认就用随仓库带的那个 overlay：它只多声明一个 custom 网关路由，
// 不改变默认模型。手机端可以把 baseUrl/key/model 随任务递过来，
// 于是「用电脑上的 DSH」不需要在电脑上先摆一堆环境变量。
const BUNDLED_PATCH = path.join(here, 'dsh-acp.patch.yml')
const PATCH_ENV = (env('DSH_PATCH') || '').trim()
const DSH_PATCH = PATCH_ENV
  ? path.resolve(here, '..', PATCH_ENV)
  : (fs.existsSync(BUNDLED_PATCH) ? BUNDLED_PATCH : '')

/** 局域网也得有个门：带了 MOSS_TOKEN 就要求同样的 x-moss-token。 */
function toolboxAllowed(req) {
  if (!TOOLBOX_ON) return false
  if (!TOOLBOX_TOKEN) return true // 只听回环的时候可以不设
  // 老客户端还在发 x-feiyu-token，两个都收。
  const given = req.headers['x-moss-token'] || req.headers['x-feiyu-token'] || ''
  return given === TOOLBOX_TOKEN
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

// 服务端退出时把 dsh 子进程一起带走：不然 Ctrl+C 之后它还在后台跑，
// 谁也不知道那台风扇是被什么吹起来的。
let shuttingDown = false
function shutdownChildren() {
  if (shuttingDown) return
  shuttingDown = true
  try {
    dshBridge?.client?.stop()
  } catch {
    /* 已经没了 */
  }
}
process.on('exit', shutdownChildren)
for (const sig of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  process.on(sig, () => {
    shutdownChildren()
    process.exit(0)
  })
}

function handleToolbox(req, res) {
  const send = (data, status = 200) => {
    if (res.writableEnded) return
    res.writeHead(status, {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'access-control-allow-origin': '*',
      'access-control-allow-headers': 'content-type,x-moss-token,x-feiyu-token',
    })
    res.end(JSON.stringify(data))
  }
  if ((req.method || 'GET').toUpperCase() === 'OPTIONS') {
    res.writeHead(204, {
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET,POST,OPTIONS',
      'access-control-allow-headers': 'content-type,x-moss-token,x-feiyu-token',
    })
    return res.end()
  }
  if (!toolboxAllowed(req)) {
    return send(
      {
        error: TOOLBOX_ON
          ? '口令不对'
          : `工具箱没开（现在监听 ${BIND_HOST_RAW}，为了安全默认只在本机回环上开；`
            + `要开就设 MOSS_TOOLBOX=1 再启动，或者只听回环）`,
      },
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
  if ((req.url || '').startsWith('/img')) return proxyImage(req, res)
  if ((req.url || '').startsWith('/fetch')) return fetchPage(req, res)
  if (req.url === '/healthz') return res.writeHead(200).end('ok')
  return serveStatic(req, res)
})

const BIND_HOST = env('HOST') || '127.0.0.1'
server.listen(PORT, BIND_HOST, () => {
  console.log(`moss web on http://${BIND_HOST}:${PORT}  (static: ${WEB_ROOT})`)
  console.log(`/v1/* -> ${UPSTREAM}`)
  if (TOOLBOX_ON) {
    console.log(`/toolbox/dsh/* -> ${DSH_BIN} (root ${DSH_ROOT}${DSH_MODEL ? `, model ${DSH_MODEL}` : ''})`)
    if (!TOOLBOX_TOKEN) console.log('toolbox: 没设 MOSS_TOKEN，只认回环来源；要跨网用必须设口令')
  } else {
    console.log(`toolbox: 关着（MOSS_TOOLBOX=${TOOLBOX_ENV || '未设'}, host=${BIND_HOST_RAW}）`)
  }
})
