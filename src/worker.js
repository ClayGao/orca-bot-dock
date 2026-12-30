import { execFile as nodeExecFile, spawn as nodeSpawn } from 'node:child_process'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { makeHelper, orcaPath, pluginKey } from './helper.js'

export const NUDGE_MS = 200
export const RELAUNCH_MS = 1500
const TROUBLE = {
  no_tools: 'Bot Dock needs the Xcode Command Line Tools. Run xcode-select --install, then click here.',
  build_failed: 'Bot Dock could not be built. Click to try again.',
  crashing: 'Bot Dock stopped several times. Click to try again.',
  no_answer: 'Bot Dock did not start. Click to try again.',
  not_mac: 'Bot Dock runs on macOS only.'
}

export function createWorker(orca, deps = {}) {
  const env = deps.env ?? process.env
  const platform = deps.platform ?? process.platform
  let nudge = null
  let again = null
  let stopped = false
  let shownText = ''

  const helper = platform === 'darwin' ? (deps.makeHelper ?? makeHelper)({
    root: deps.root ?? fileURLToPath(new URL('..', import.meta.url)),
    state: deps.state ?? join(homedir(), 'Library/Application Support/bot-dock'),
    key: deps.key ?? pluginKey(import.meta.url),
    orcaPid: deps.orcaPid ?? process.ppid,
    orca: deps.orca ?? orcaPath(env),
    env,
    spawn: deps.spawn ?? nodeSpawn,
    execFile: deps.execFile ?? nodeExecFile,
    extra: deps.extra ?? [],
    onLost: () => {
      if (stopped) return
      again = setTimeout(() => void start(), RELAUNCH_MS)
    }
  }) : null

  async function show(text, tone, tooltip) {
    const key = `${text}|${tone}|${tooltip}`
    if (stopped || key === shownText) return
    shownText = key
    try {
      await orca.host.call('statusBar.update', { id: 'bot-dock', text, tone, tooltip, visible: true })
    } catch {
      shownText = ''
    }
  }

  const ready = (reply) => show('Bot Dock', 'neutral', reply.hidden ? 'Bot Dock is hidden. Click to show it.' : 'Bot Dock: click to show or hide')

  async function trouble(code) {
    orca.log(`bot dock: ${code}`)
    void show('Bot Dock', 'warning', TROUBLE[code] ?? TROUBLE.no_answer)
  }

  async function start() {
    if (stopped) return null
    if (!helper) {
      await trouble('not_mac')
      return null
    }
    const slow = setTimeout(() => void show('Bot Dock: building…', 'neutral', 'Bot Dock is being built. This happens once and takes about a minute.'), 1500)
    try {
      const reply = await helper.connect()
      if (reply) void ready(reply)
      return reply
    } catch (error) {
      await trouble(typeof error?.code === 'string' ? error.code : 'no_answer')
      return null
    } finally {
      clearTimeout(slow)
    }
  }

  function command(verb) {
    return async () => {
      if (!helper) return TROUBLE.not_mac
      if (!helper.attached) {
        helper.forgive()
        const reply = await start()
        if (!reply) return TROUBLE.no_answer
        if (verb === 'toggle' && !reply.hidden) return undefined
      }
      const reply = await helper.ask(verb)
      if (!reply?.ok) return TROUBLE.no_answer
      void ready(reply)
      return undefined
    }
  }

  orca.commands.register('bot-dock.toggle', command('toggle'))
  for (const place of ['left', 'right', 'top']) orca.commands.register(`bot-dock.${place}`, command(`place ${place}`))
  orca.events.on('agent.status.changed', () => {
    if (nudge || stopped || !helper?.attached) return
    nudge = setTimeout(() => {
      nudge = null
      if (helper.attached) void helper.ask('nudge')
    }, NUDGE_MS)
  })

  function stop() {
    stopped = true
    clearTimeout(nudge)
    clearTimeout(again)
    helper?.close()
  }

  const started = deps.autostart === false ? Promise.resolve(null) : start()
  return { start, stop, started, helper }
}

let instance = null

export default function activate(orca) {
  instance = createWorker(orca)
}

export function deactivate() {
  instance?.stop()
  instance = null
}
