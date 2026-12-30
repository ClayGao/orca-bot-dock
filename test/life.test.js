import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { test } from 'node:test'
import { createWorker } from '../src/worker.js'
import { alive, bench, fakeApi, root, until } from './kit.js'

const RUNTIME = '/Applications/Orca.app/Contents/Resources/runtime/bun-aot/orca-runtime'
const together = { concurrency: 4 }

async function begin(b) {
  const api = fakeApi()
  const worker = createWorker(api, { state: b.state, orca: b.orca, orcaPid: b.app.pid, extra: ['--headless'], env: process.env })
  const reply = await worker.started
  assert.ok(reply?.ok, `did not start: ${api.logs}`)
  b.pids.add(reply.pid)
  return { api, worker, pid: reply.pid }
}

test('the helper', together, async (t) => {
  await Promise.all([
    t.test('outlives its worker while the plugin is on, and the next worker finds it again', async (t) => {
      const b = bench(t)
      const first = await begin(b)
      first.worker.stop()
      assert.ok(await until(() => b.calls().includes('plugin list --json')))
      await new Promise((resolve) => setTimeout(resolve, 2500))
      assert.ok(alive(first.pid))
      const second = await begin(b)
      assert.equal(second.pid, first.pid)
      second.worker.stop()
    }),
    t.test('ends after the plugin is turned off', async (t) => {
      const b = bench(t)
      const { worker, pid } = await begin(b)
      b.setStatus('disabled')
      worker.stop()
      assert.ok(await until(() => !alive(pid)))
      assert.ok(!existsSync(join(b.state, 's')))
    }),
    t.test('ends at once when Orca ends, with or without a worker', async (t) => {
      const b = bench(t)
      const { worker, pid } = await begin(b)
      worker.stop()
      b.app.kill('SIGKILL')
      assert.ok(await until(() => !alive(pid), 2000))
    }),
    t.test('does what the commands say, and remembers the position', async (t) => {
      const b = bench(t)
      const { api, worker } = await begin(b)
      assert.equal(await api.commandsMap.get('bot-dock.left')(), undefined)
      assert.equal((await worker.helper.ask('hello')).place, 'left')
      assert.equal(await api.commandsMap.get('bot-dock.toggle')(), undefined)
      assert.equal((await worker.helper.ask('hello')).hidden, true)
      assert.equal(await api.commandsMap.get('bot-dock.top')(), undefined)
      assert.deepEqual(JSON.parse(readFileSync(join(b.state, 'prefs.json'), 'utf8')), { place: 'top', hidden: false })
      api.fire('agent.status.changed')
      worker.stop()
    }),
    t.test('comes back after a crash', async (t) => {
      const b = bench(t)
      const { worker, pid } = await begin(b)
      process.kill(pid, 'SIGKILL')
      assert.ok(await until(async () => {
        const next = worker.helper.attached ? await worker.helper.ask('hello') : null
        if (next?.pid && next.pid !== pid) b.pids.add(next.pid)
        return next?.pid && next.pid !== pid
      }))
      worker.stop()
    }),
    t.test('is only one per folder', async (t) => {
      const b = bench(t)
      const { worker, pid } = await begin(b)
      const other = spawn(worker.helper.binary, ['--live', '--state', b.state, '--plugin', 'local.bot-dock', '--orca-pid', String(b.app.pid), '--orca', b.orca, '--headless'], { stdio: 'ignore' })
      b.pids.add(other.pid)
      const code = await new Promise((resolve) => other.once('exit', resolve))
      assert.equal(code, 75)
      assert.ok(alive(pid))
      worker.stop()
    }),
    t.test('runs under the plugin host that Orca ships', { skip: !existsSync(RUNTIME) }, async (t) => {
      const b = bench(t)
      const log = join(b.dir, 'log')
      const host = spawn(RUNTIME, ['--orca-internal-child', 'plugin-host-entry'], {
        stdio: ['ignore', 'ignore', 'ignore', 'ipc'],
        serialization: 'json',
        env: { HOME: process.env.HOME, PATH: '/usr/bin:/bin', BOT_DOCK_TEST_STATE: b.state, BOT_DOCK_TEST_ORCA: b.orca, BOT_DOCK_TEST_LOG: log }
      })
      t.after(() => host.kill('SIGKILL'))
      host.send({ orca: 1, kind: 'evt', event: 'init', payload: { pluginId: 'local.bot-dock', pluginRoot: root, mainEntry: 'test/host/main.mjs', grantedCapabilities: ['agent:read'] } })
      assert.ok(await until(() => existsSync(log) && readFileSync(log, 'utf8').endsWith('\n')), 'the worker answered')
      const { reply, bun } = JSON.parse(readFileSync(log, 'utf8'))
      assert.ok(reply?.ok && bun, JSON.stringify({ reply, bun }))
      b.pids.add(reply.pid)
      b.setStatus('idle')
      host.send({ orca: 1, kind: 'evt', event: 'shutdown' })
      assert.ok(await until(() => host.exitCode !== null || host.signalCode !== null))
      await new Promise((resolve) => setTimeout(resolve, 1200))
      assert.ok(alive(reply.pid), 'stays when an idle worker is stopped')
      b.setStatus('disabled')
      assert.ok(await until(() => !alive(reply.pid)), 'ends after disable')
    })
  ])
})
