import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

function setup(t) {
  const cwd = mkdtempSync(join(tmpdir(), 'midnight test '))
  t.after(() => rmSync(cwd, { recursive: true, force: true }))
  const env = { ...process.env, PATH: cwd + ':' + process.env.PATH }
  const run = (exe, ...args) => execFileSync(exe, args, { cwd, env, stdio: 'pipe', timeout: 30000 })
  const demo = (...args) =>
    run(process.execPath, fileURLToPath(new URL('../cli.mjs', import.meta.url)), ...args)
  const color = (name, length) =>
    run('ffmpeg', '-f', 'lavfi', '-i', `color=${name}:s=160x320:r=30:d=${length}`, name + '.mp4')
  const frames = (path) =>
    Number(
      run(
        'ffprobe',
        '-v',
        'error',
        '-select_streams',
        'v:0',
        '-show_entries',
        'stream=nb_frames',
        '-of',
        'csv=p=0',
        path,
      ),
    )
  return { cwd, run, demo, color, frames }
}

test('the shorter take ends the comparison and before stays left', (t) => {
  const { cwd, run, demo, color, frames } = setup(t)
  color('red', 1)
  color('blue', 2)
  const compare = () => demo('compare', 'red.mp4', 'blue.mp4', 'pair.mp4')
  compare()
  assert.equal(frames('pair.mp4'), 30)
  assert.ok(existsSync(join(cwd, 'pair.json')))
  const pixel = (x) =>
    run(
      'ffmpeg',
      '-i',
      'pair.mp4',
      '-vf',
      'crop=2:2:' + x + ':600',
      '-frames:v',
      '1',
      '-pix_fmt',
      'rgb24',
      '-f',
      'rawvideo',
      '-',
    )
  assert.ok(pixel(250)[0] > 200)
  assert.ok(pixel(800)[2] > 200)
  assert.throws(compare, /Already exists/)
  assert.equal(frames('pair.mp4'), 30)
})

test('capture stops on time, passes the device and discards a failed take', (t) => {
  const { cwd, demo, color, frames } = setup(t)
  color('red', 1)
  writeFileSync(
    join(cwd, 'xcrun'),
    `#!/usr/bin/env node
const fs = require("node:fs")
if (process.argv.slice(2,-1).join(" ") !== "simctl io test-device recordVideo --codec=h264") process.exit(1)
process.on("SIGINT", () => {
  fs.copyFileSync("red.mp4", process.argv.at(-1))
  process.exit(0)
})
setInterval(() => {}, 100)
`,
    { mode: 0o755 },
  )
  const capture = (code) =>
    demo(
      'capture',
      'take.mp4',
      '--device',
      'test-device',
      '--seconds',
      '2',
      '--',
      process.execPath,
      '-e',
      code,
    )
  assert.throws(() => capture('process.exit(1)'), /Interaction failed/)
  assert.ok(!existsSync(join(cwd, 'take.mp4')))
  capture('if (process.env.DEMO_DEVICE !== "test-device") process.exit(1)')
  assert.equal(frames('take.mp4'), 60)
})

test('motion opens both modes and renders the five-second toggle', (t) => {
  const { cwd, demo, color, frames } = setup(t)
  color('red', 1)
  color('blue', 1)
  writeFileSync(
    join(cwd, 'xcrun'),
    `#!/usr/bin/env node
const fs = require("node:fs")
const args = process.argv.slice(2)
if (args[1] === "openurl") {
  fs.appendFileSync("links", args.join(" ") + "\\n")
  fs.writeFileSync("started", String(Date.now()))
  process.exit(0)
}
if (Date.now() - Number(fs.readFileSync("started")) < 950) process.exit(1)
const file = fs.readFileSync("links", "utf8").includes("after") ? "blue.mp4" : "red.mp4"
process.on("SIGINT", () => {
  fs.copyFileSync(file, args.at(-1))
  process.exit(0)
})
setInterval(() => {}, 100)
`,
    { mode: 0o755 },
  )
  demo('motion', 'demo.mp4', '--device', 'mock', '--base-url', 'exp://localhost:1234/')
  assert.equal(
    readFileSync(join(cwd, 'links'), 'utf8'),
    'simctl openurl mock exp://localhost:1234/--/demo/before\nsimctl openurl mock exp://localhost:1234/--/demo/after\n',
  )
  for (const name of ['demo', 'demo-before', 'demo-after']) assert.equal(frames(name + '.mp4'), 150)
  const { media } = JSON.parse(readFileSync(join(cwd, 'demo.json')))
  assert.equal(media.beforeTitle.text, 'MOTION OFF')
  assert.equal(media.afterTitle.text, 'MOTION ON')
})

test('demo includes shared Blood files and cannot overwrite an app', (t) => {
  const { cwd, demo } = setup(t)
  demo('demo')
  const read = (path) => readFileSync(join(cwd, path), 'utf8')
  assert.match(read('src/timeline.blood'), /pub fn orbit/)
  assert.match(read('src/main.blood'), /sculpture\(ms,/)
  assert.equal(
    JSON.parse(read('package.json')).dependencies['blood-native-motion'],
    JSON.parse(readFileSync(new URL('../package.json', import.meta.url))).version,
  )
  writeFileSync(join(cwd, 'src/main.blood'), 'custom')
  assert.throws(() => demo('demo'), /Already exists/)
  assert.equal(read('src/main.blood'), 'custom')
  demo('opencode')
  assert.match(read('.opencode/commands/motion.md'), /compare/)
  assert.throws(() => demo('opencode'), /EEXIST/)
})

test('init checks for conflicts before writing', (t) => {
  const { cwd, demo, run } = setup(t)
  run('mkdir', 'src')
  writeFileSync(join(cwd, 'src/package.blood'), 'Package { name: "app" }')
  writeFileSync(join(cwd, 'src/timeline.blood'), 'custom')
  assert.throws(() => demo('init'), /Already exists/)
  assert.ok(!existsSync(join(cwd, 'src/motion.blood')))
  rmSync(join(cwd, 'src/timeline.blood'))
  demo('init')
  assert.ok(existsSync(join(cwd, 'src/motion.blood')))
})

test('clock releases the animation frame and sound forwards the cue', async (t) => {
  const { motionService } = await import('../index.js')
  let tick, removed, cue
  t.after(() => {
    delete globalThis.requestAnimationFrame
    delete globalThis.cancelAnimationFrame
  })
  globalThis.requestAnimationFrame = (fn) => {
    tick = fn
    return 9
  }
  globalThis.cancelAnimationFrame = (id) => {
    removed = id
  }
  const service = motionService((i) => {
    cue = i
  })
  const frames = []
  const subscription = service.addListener('clock', (x) => frames.push(x.ms))
  tick()
  subscription.remove()
  tick()
  assert.equal(frames.length, 1)
  assert.equal(removed, 9)
  service.hit(3)
  assert.equal(cue, 3)
})

test('flight ships the hinge module, shared solver and film together', (t) => {
  const { cwd, demo } = setup(t)
  demo('flight')
  const read = (file) => readFileSync(join(cwd, file), 'utf8')
  assert.match(read('src/timeline.blood'), /pub fn fly/)
  assert.match(read('src/main.blood'), /fly\(mut s.ball/)
  assert.match(read('film.blood'), /fly\(mut b/)
  assert.match(read('modules/flight/ios/FlightHingeModule.swift'), /UIHingeInteraction/)
  assert.throws(() => demo('flight'))
})

test('midnight shares the eclipse and keeps the painter outside app sources', (t) => {
  const { cwd, demo } = setup(t)
  demo('midnight')
  for (const file of ['src/main.blood', 'film.blood']) {
    assert.match(readFileSync(join(cwd, file), 'utf8'), /ember\(t,/)
  }
  assert.equal(readFileSync(join(cwd, 'face.jpg')).readUInt16BE(), 0xffd8)
  assert.throws(() => demo('midnight'))
})

test('Phase adds film playback only when requested and preserves existing media', t => {
  const { cwd, demo, color } = setup(t)
  color('red', 1)
  assert.throws(() => demo('demo', '--film', 'red.wav'), /MP4/)
  assert.ok(!existsSync(join(cwd,'src')))
  demo('demo', '--film', 'red.mp4')
  const read = name => readFileSync(join(cwd,name))
  assert.deepEqual(read('Phase.mp4'), read('red.mp4'))
  assert.match(String(read('src/film_config.blood')), /= true/)
  assert.ok(JSON.parse(read('package.json')).dependencies['expo-video'])
  assert.throws(() => demo('demo','--film','red.mp4'), /Already exists/)
})
