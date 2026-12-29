import test from 'node:test'
import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

test('generate only available commands without replacing an installed pack', t => {
  const root = mkdtempSync(join(tmpdir(), 'bn launcher '))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const script = fileURLToPath(new URL('pack.mjs', import.meta.url))
  const generate = folder => spawnSync(process.execPath, [script, 'create', root, join(root,folder), 'device', 'emulator-5554'], {env:{...process.env, ANDROID_NDK_HOME:'/test ndk',BUILD_TOOLS:'36.0.1'}})
  const read = folder => readFileSync(join(root,folder,'switchblade.toml'),'utf8')
  assert.notEqual(generate('empty').status, 0)
  mkdirSync(join(root,'src'))
  writeFileSync(join(root,'src/main.blood'),'namespace app')
  assert.equal(generate('simple').status,0)
  const original = read('simple')
  assert.equal(JSON.parse(readFileSync(join(root,'simple','project.json'),'utf8')).env.ANDROID_NDK_HOME,'/test ndk')
  assert.equal(JSON.parse(readFileSync(join(root,'simple','project.json'),'utf8')).env.BUILD_TOOLS,'36.0.1')
  assert.match(original,/run-android/)
  assert.match(original,/run-ios/)
  assert.doesNotMatch(original,/replay-|record-|name = "verify"/)
  writeFileSync(join(root,'regression.yaml'),'')
  writeFileSync(join(root,'verify.json'),'{"expect":["screen/title","Inbox"]}')
  assert.notEqual(generate('simple').status,0)
  assert.equal(read('simple'),original)
  assert.equal(generate('full').status,0)
  assert.match(read('full'),/record-ios/)
  assert.match(read('full'),/replay-android/)
  assert.match(read('full'),/name = "verify"/)
})
