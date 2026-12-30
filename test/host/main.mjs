import { appendFileSync } from 'node:fs'
import { createWorker } from '../../src/worker.js'

const { BOT_DOCK_TEST_STATE: state, BOT_DOCK_TEST_ORCA: orca, BOT_DOCK_TEST_LOG: log } = process.env
let worker = null

export default function activate(api) {
  worker = createWorker(api, { state, orca, extra: ['--headless'] })
  void worker.started.then((reply) => appendFileSync(log, `${JSON.stringify({ reply, bun: process.versions.bun ?? null })}\n`))
}

export function deactivate() {
  worker.stop()
}
