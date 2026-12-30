import { createHash } from 'node:crypto'
import { accessSync, constants, existsSync, mkdirSync, readFileSync, readdirSync, rmSync } from 'node:fs'
import net from 'node:net'
import { homedir } from 'node:os'
import { join } from 'node:path'

export const DEFAULT_ORCA = '/Applications/Orca.app/Contents/Resources/bin/orca'
export const MAX_STARTS = 3
export const START_WINDOW_MS = 5 * 60 * 1000
const BINARY = /^bot-dock-[0-9a-f]{16}(\.new\.\d+)?$/
const KEEP_ENV = ['HOME', 'USER', 'LOGNAME', 'TMPDIR', 'LANG', 'ORCA_USER_DATA_PATH']

export const VERBS = Object.freeze(['hello', 'nudge', 'toggle', 'show', 'hide', 'open', 'close', 'quit', 'place left', 'place right', 'place top'])

export function sourceHash(root) {
  const hash = createHash('sha256')
  for (const folder of ['native/Core', 'native/App']) {
    for (const name of readdirSync(join(root, folder)).filter((n) => n.endsWith('.swift')).sort()) {
      hash.update(`${folder}/${name}\0`)
      hash.update(readFileSync(join(root, folder, name)))
    }
  }
  hash.update(readFileSync(join(root, 'scripts/build.sh')))
  return hash.digest('hex').slice(0, 16)
}

export function helperEnv(env) {
  const out = { PATH: '/usr/bin:/bin:/usr/sbin:/sbin' }
  for (const key of KEEP_ENV) if (typeof env[key] === 'string') out[key] = env[key]
  return out
}

export function orcaPath(env, runnable = canRun, home = homedir()) {
  const named = env.ORCA_CLI_COMMAND
  if (typeof named === 'string' && named.startsWith('/') && runnable(named)) return named
  const own = join(home, DEFAULT_ORCA)
  return !runnable(DEFAULT_ORCA) && runnable(own) ? own : DEFAULT_ORCA
}

export function canRun(path) {
  try {
    accessSync(path, constants.X_OK)
    return true
  } catch {
    return false
  }
}

export function pluginKey(url) {
  const found = new URL('..', url).pathname.match(/\/plugins\/([A-Za-z0-9][A-Za-z0-9-]{0,63}\.bot-dock)\/[0-9a-f]{64}\/$/)
  return found ? found[1] : 'local.bot-dock'
}

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export function makeHelper({ root, state, key, orcaPid, orca, env, spawn, execFile, extra = [], now = () => Date.now(), onLost = () => {}, tries = 60 }) {
  const build = sourceHash(root)
  const binary = join(state, 'bin', `bot-dock-${build}`)
  let socket = null
  let closed = false
  let compiling = null
  let connecting = null
  let starts = []
  const waiting = []

  const run = (file, args, options) =>
    new Promise((resolve) => execFile(file, args, options, (error, stdout, stderr) => resolve({ error, stderr: String(stderr ?? '') })))

  async function compile() {
    if (canRun(binary)) return
    const tools = await run('/usr/bin/xcode-select', ['-p'], { env: helperEnv(env), timeout: 10000 })
    if (tools.error) throw Object.assign(new Error('needs the Xcode Command Line Tools'), { code: 'no_tools' })
    mkdirSync(join(state, 'bin'), { recursive: true, mode: 0o700 })
    const made = await run('/bin/bash', [join(root, 'scripts/build.sh'), binary], { env: helperEnv(env), timeout: 10 * 60 * 1000, maxBuffer: 8 * 1024 * 1024 })
    if (made.error || !canRun(binary)) throw Object.assign(new Error('could not be built'), { code: 'build_failed', detail: made.stderr.slice(-2000) })
    for (const name of readdirSync(join(state, 'bin'))) {
      if (BINARY.test(name) && name !== `bot-dock-${build}`) rmSync(join(state, 'bin', name), { force: true })
    }
  }

  function dial() {
    return new Promise((resolve) => {
      const path = join(state, 's')
      if (!existsSync(path)) return resolve(null)
      const link = net.connect(path)
      const fail = () => {
        link.destroy()
        resolve(null)
      }
      link.once('error', fail)
      link.once('connect', () => {
        link.off('error', fail)
        resolve(link)
      })
    })
  }

  function attach(link) {
    let text = ''
    link.setEncoding('utf8')
    link.on('error', () => {})
    link.on('data', (chunk) => {
      text += chunk
      for (let end = text.indexOf('\n'); end >= 0; end = text.indexOf('\n')) {
        const line = text.slice(0, end)
        text = text.slice(end + 1)
        let reply = null
        try {
          reply = JSON.parse(line)
        } catch {
          reply = { ok: false }
        }
        waiting.shift()?.(reply)
      }
    })
    link.on('close', () => {
      if (socket !== link) return
      socket = null
      for (const settle of waiting.splice(0)) settle(null)
      if (!closed) onLost()
    })
    socket = link
  }

  function ask(verb) {
    if (!VERBS.includes(verb)) throw new Error('refused: not a known request')
    if (!socket) return Promise.resolve(null)
    if (verb === 'nudge') {
      socket.write('nudge\n')
      return Promise.resolve({ ok: true })
    }
    return new Promise((resolve) => {
      const timer = setTimeout(() => settle(null), 5000)
      const settle = (reply) => {
        clearTimeout(timer)
        resolve(reply)
      }
      waiting.push(settle)
      socket.write(`${verb}\n`)
    })
  }

  function launch() {
    starts = starts.filter((at) => now() - at < START_WINDOW_MS)
    if (starts.length >= MAX_STARTS) throw Object.assign(new Error('stopped too often'), { code: 'crashing' })
    starts.push(now())
    const child = spawn(binary, ['--live', '--state', state, '--plugin', key, '--orca-pid', String(orcaPid), '--orca', orca, '--build', build, ...extra], {
      detached: true,
      stdio: 'ignore',
      env: helperEnv(env)
    })
    child.on('error', () => {})
    child.unref()
  }

  async function reach() {
    const found = await dial()
    if (found) {
      attach(found)
      const reply = await ask('hello')
      if (reply?.build === build) return reply
      const old = socket
      socket = null
      waiting.length = 0
      old?.end('quit\n')
      await wait(300)
    }
    compiling = compile()
    await compiling
    if (closed) return null
    launch()
    for (let i = 0; i < tries && !closed; i++) {
      await wait(100)
      const link = await dial()
      if (!link) continue
      if (closed) {
        link.destroy()
        return null
      }
      attach(link)
      const reply = await ask('hello')
      if (reply?.build === build) return reply
    }
    if (closed) return null
    throw Object.assign(new Error('did not answer'), { code: 'no_answer' })
  }

  function connect() {
    if (closed) return Promise.resolve(null)
    if (socket) return ask('hello')
    connecting ??= reach().finally(() => {
      connecting = null
    })
    return connecting
  }

  function forgive() {
    starts = []
  }

  function close() {
    closed = true
    const link = socket
    socket = null
    link?.end()
    link?.unref()
  }

  return { connect, ask, close, forgive, build, binary, get attached() { return socket !== null } }
}
