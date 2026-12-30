import { spawn, spawnSync } from 'node:child_process'
import { chmodSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { sourceHash } from '../src/helper.js'

export const root = fileURLToPath(new URL('..', import.meta.url))
export const dev = join(root, 'build/dev')
export const alive = (pid) => {
  try {
    process.kill(pid, 0)
    return true
  } catch {
    return false
  }
}

export const until = async (fact, ms = 8000) => {
  const end = Date.now() + ms
  while (Date.now() < end) {
    if (await fact()) return true
    await new Promise((resolve) => setTimeout(resolve, 25))
  }
  return false
}

export function bench(t, { built = true } = {}) {
  const dir = mkdtempSync('/tmp/bot-dock-test-')
  const state = join(dir, 'state')
  const orca = join(dir, 'orca')
  const setStatus = (status) => writeFileSync(join(dir, 'status'), status)
  setStatus('running')
  writeFileSync(join(dir, 'calls'), '')
  writeFileSync(orca, `#!/bin/bash
echo "$*" >> '${dir}/calls'
case "$1 $2" in
  "plugin list") printf '{"ok":true,"result":{"plugins":[{"pluginKey":"local.bot-dock","status":"%s"}]}}' "$(cat '${dir}/status')" ;;
  "bot list") echo '{"ok":true,"result":{"bots":[]}}' ;;
  *) echo '{"ok":true,"result":{}}' ;;
esac
`)
  chmodSync(orca, 0o755)
  const app = spawn('/bin/sleep', ['120'], { stdio: 'ignore' })
  if (built) {
    mkdirSync(join(state, 'bin'), { recursive: true })
    copyFileSync(dev, join(state, 'bin', `bot-dock-${sourceHash(root)}`))
  }
  const pids = new Set()
  t.after(() => {
    app.kill('SIGKILL')
    for (const pid of pids) if (alive(pid)) process.kill(pid, 'SIGKILL')
    rmSync(dir, { recursive: true, force: true, maxRetries: 20, retryDelay: 50 })
  })
  return { dir, state, orca, app, setStatus, pids, calls: () => readFileSync(join(dir, 'calls'), 'utf8').trim().split('\n').filter(Boolean) }
}

export function fakeApi() {
  const commands = new Map()
  const events = new Map()
  const bar = []
  const logs = []
  return {
    commands: { register: (id, run) => commands.set(id, run) },
    events: { on: (name, run) => events.set(name, run) },
    host: { call: async (method, params) => void bar.push({ method, ...params }) },
    log: (line) => logs.push(line),
    commandsMap: commands,
    fire: (name) => events.get(name)?.({}),
    bar,
    logs
  }
}

export const runDev = (args) => spawnSync(dev, args, { encoding: 'utf8', timeout: 10000 })
export const hasDev = () => existsSync(dev)
