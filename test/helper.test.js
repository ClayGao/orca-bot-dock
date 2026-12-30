import assert from 'node:assert/strict'
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { test } from 'node:test'
import { DEFAULT_ORCA, helperEnv, makeHelper, orcaPath, pluginKey, sourceHash } from '../src/helper.js'
import { createWorker } from '../src/worker.js'
import { bench, fakeApi, root, runDev } from './kit.js'

test('the helper gets a small, clean environment', () => {
  assert.deepEqual(helperEnv({ HOME: '/h', PATH: '/evil', SECRET_TOKEN: 'x', NODE_CHANNEL_FD: '3', BUN_OPTIONS: '--smol', ORCA_PAIRING_CODE: 'x' }), { PATH: '/usr/bin:/bin:/usr/sbin:/sbin', HOME: '/h' })
})

test('the plugin key comes from the install folder', () => {
  const hash = 'a'.repeat(64)
  assert.equal(pluginKey(`file:///x/plugins/some-owner.bot-dock/${hash}/src/helper.js`), 'some-owner.bot-dock')
  assert.equal(pluginKey(`file:///x/plugins/evil.bot-dockx/${hash}/src/helper.js`), 'local.bot-dock')
  assert.equal(pluginKey('file:///Users/me/bot-dock/src/helper.js'), 'local.bot-dock')
})

test('only an absolute orca that can run is taken from the environment', () => {
  assert.equal(orcaPath({ ORCA_CLI_COMMAND: '/a/orca' }, () => true), '/a/orca')
  assert.equal(orcaPath({ ORCA_CLI_COMMAND: '/a/orca' }, () => false), DEFAULT_ORCA)
  assert.equal(orcaPath({ ORCA_CLI_COMMAND: 'orca' }, () => true), DEFAULT_ORCA)
})

test('an Orca in the Applications folder of the user is found when there is no other', () => {
  const own = `/Users/me${DEFAULT_ORCA}`
  assert.equal(orcaPath({}, (path) => path === own, '/Users/me'), own)
  assert.equal(orcaPath({}, () => true, '/Users/me'), DEFAULT_ORCA)
  assert.equal(orcaPath({}, () => false, '/Users/me'), DEFAULT_ORCA)
})

test('a new build removes old builds and halves of builds, and nothing else', async (t) => {
  const { state } = bench(t, { built: false })
  const bin = join(state, 'bin')
  mkdirSync(bin, { recursive: true })
  const old = `bot-dock-${'0'.repeat(16)}`
  for (const name of [old, `${old}.new.123`, 'notes.txt']) writeFileSync(join(bin, name), '')
  const execFile = (file, args, options, done) => {
    if (args[1]) writeFileSync(args[1], '', { mode: 0o755 })
    done(null, '', '')
  }
  const helper = makeHelper({ root, state, key: 'local.bot-dock', orcaPid: 2, orca: '/x', env: {}, tries: 0, execFile, spawn: () => ({ on() {}, unref() {} }) })
  await assert.rejects(helper.connect())
  assert.deepEqual(readdirSync(bin).sort(), [`bot-dock-${helper.build}`, 'notes.txt'].sort())
})

test('unknown requests are refused before they are written', (t) => {
  const { state } = bench(t, { built: false })
  const helper = makeHelper({ root, state, key: 'local.bot-dock', orcaPid: 2, orca: '/x', env: {}, spawn: assert.fail, execFile: assert.fail })
  for (const verb of ['', 'place', 'place up', 'quit\nhello', 'send hi']) assert.throws(() => helper.ask(verb), /refused/)
})

test('without the Command Line Tools nothing is built or started, and the status bar says why', async (t) => {
  const { state } = bench(t, { built: false })
  const api = fakeApi()
  const ran = []
  const worker = createWorker(api, { state, orcaPid: 2, spawn: assert.fail, execFile: (file, args, options, done) => (ran.push(file), done(new Error('none'), '', '')) })
  assert.equal(await worker.started, null)
  assert.deepEqual(ran, ['/usr/bin/xcode-select'])
  assert.match(api.bar.at(-1).tooltip, /xcode-select --install/)
  worker.stop()
})

test('a helper that dies at once is not started forever', async (t) => {
  const { state } = bench(t)
  let started = 0
  const helper = makeHelper({ root, state, key: 'local.bot-dock', orcaPid: 2, orca: '/x', env: {}, tries: 1, execFile: assert.fail, spawn: () => (started++, { on() {}, unref() {} }) })
  for (let i = 0; i < 6; i++) await assert.rejects(helper.connect())
  assert.equal(started, 3)
  helper.forgive()
  await assert.rejects(helper.connect())
  assert.equal(started, 4)
})

test('other systems are told no', async () => {
  const api = fakeApi()
  await createWorker(api, { platform: 'linux' }).started
  assert.match(api.bar.at(-1).tooltip, /macOS only/)
})

test('without exact arguments the program stops and never shows a window', () => {
  const cases = [[], ['--live'], ['live'], ['--live', '--state', 'x', '--plugin', 'local.bot-dock', '--orca-pid', '2'], ['--live', '--state', '/tmp/x', '--plugin', 'bad key', '--orca-pid', '2'], ['--live', '--state', '/tmp/x', '--plugin', 'local.bot-dock', '--orca-pid', '1'], ['--live', '--headles'], ['--measure'], ['--measure', '--x'], ['--render', 'open'], ['--film', 'nope', '--out', '/tmp/x'], ['--help']]
  for (const args of cases) assert.equal(runDev(args).status, 64, args.join(' '))
  assert.equal(runDev(['--version']).stdout.trim(), JSON.parse(readFileSync(`${root}/package.json`, 'utf8')).version)
})

test('the source hash is stable and the manifest matches the package', () => {
  assert.match(sourceHash(root), /^[0-9a-f]{16}$/)
  assert.equal(sourceHash(root), sourceHash(root))
  const read = (name) => JSON.parse(readFileSync(`${root}/${name}`, 'utf8'))
  assert.equal(read('orca-plugin.json').version, read('package.json').version)
  assert.deepEqual(read('orca-plugin.json').capabilities, [{ kind: 'agent:read' }])
})
