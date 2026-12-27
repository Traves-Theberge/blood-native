#!/usr/bin/env node
import { spawn, execFileSync } from 'node:child_process'
import { readFileSync, existsSync, linkSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { setTimeout as sleep } from 'node:timers/promises'
import { parseArgs } from 'node:util'

const usage = [
  'blood-native-motion init | midnight | flight | demo [--sound hit.wav] [--film Phase.mp4] | opencode',
  'blood-native-motion render src/timeline.blood film.mp4 [--painter main.blood] [--sound hit.wav]',
  'blood-native-motion motion comparison.mp4 [--device booted] [--base-url exp://127.0.0.1:8097]',
  'blood-native-motion capture take.mp4 [--device booted] [--seconds 20] [-- executable args...]',
  'blood-native-motion compare before.mp4 after.mp4 comparison.mp4',
].join('\n')

function run(command, args) {
  return execFileSync(command, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] })
}

function project(...args) {
  const raw = process.env.BLOODSHOT_PROJECT
    ? run(process.env.BLOODSHOT_PROJECT, args)
    : run('bloodshot', ['project', ...args])
  return JSON.parse(raw)
}

function available(path) {
  if (existsSync(path)) throw Error('Already exists: ' + path)
  return path
}

async function record(file, device, seconds, action) {
  const recorder = spawn('xcrun', ['simctl', 'io', device, 'recordVideo', '--codec=h264', file], {
    stdio: 'inherit',
  })
  let interaction
  let error
  let stopping = false
  function stop(reason) {
    error ??= reason
    stopping = true
    recorder.kill('SIGINT')
  }
  const interrupt = () => stop(Error('Interrupted'))
  process.once('SIGINT', interrupt)
  process.once('SIGTERM', interrupt)
  const timer = setTimeout(() => stop(), seconds * 1000)
  const start = setTimeout(() => {
    if (!action.length || stopping) return
    interaction = spawn(action[0], action.slice(1), {
      stdio: 'inherit',
      env: { ...process.env, DEMO_DEVICE: device },
    })
    interaction.once('error', stop)
    interaction.once('close', (code) => {
      if (code !== 0) stop(Error('Interaction failed'))
    })
  }, 1000)
  try {
    const code = await new Promise((accept, reject) => {
      recorder.once('error', reject)
      recorder.once('close', accept)
    })
    if (error) throw error
    if (!stopping || (code !== 0 && code !== 130 && code !== null)) throw Error('Simulator recording failed')
    if (interaction && interaction.exitCode === null)
      throw Error('Interaction still running. Increase --seconds.')
  } finally {
    clearTimeout(start)
    clearTimeout(timer)
    interaction?.kill()
    process.off('SIGINT', interrupt)
    process.off('SIGTERM', interrupt)
  }
}

async function capture(args, temp, movie) {
  const split = args.indexOf('--')
  const {
    values: { device, seconds },
    positionals,
  } = parseArgs({
    args: split < 0 ? args : args.slice(0, split),
    allowPositionals: true,
    options: { device: { type: 'string', default: 'booted' }, seconds: { type: 'string', default: '20' } },
  })
  if (positionals.length !== 1 || !(+seconds >= 2 && +seconds <= 3600)) throw Error(usage)
  const raw = join(temp, 'raw.mov')
  await record(raw, device, Number(seconds), split < 0 ? [] : args.slice(split + 1))
  run('ffmpeg', [
    '-v',
    'error',
    '-i',
    raw,
    '-vf',
    'fps=30,tpad=stop_mode=clone:stop_duration=' + seconds,
    '-t',
    seconds,
    '-an',
    '-c:v',
    'libx264',
    '-preset',
    'veryfast',
    '-crf',
    '16',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    movie,
  ])
}

function compare([before, after], output, movie, labels = ['BEFORE', 'AFTER']) {
  const timeline = available(output.slice(0, -4) + '.json')
  const files = [resolve(before), resolve(after)]
  const duration = Math.min(
    ...files.map((file) => {
      const [source] = project('probe', file).sources
      if (!source.video || !(Number(source.duration) >= 1 / 30)) throw Error('Expected video: ' + file)
      return Math.floor(Number(source.duration) * 30)
    }),
  )
  const media = { background: { type: 'solid', color: '#101115' } }
  const clips = []
  function layer(src, rect) {
    clips.push({ id: src + 'Layer', src, rect, at: 0, in: 0, duration, audio: false, track: clips.length })
  }
  layer('background', [0, 0, 1080, 1200])
  for (const [index, key] of ['before', 'after'].entries()) {
    const x = 28 + index * 526
    media[key] = relative(dirname(output), files[index])
    media[key + 'Title'] = {
      type: 'text',
      text: labels[index],
      size: 32,
      color: index ? '#FF947D' : '#D8D8DE',
      weight: 'bold',
      align: 'center',
    }
    layer(key, [x, 94, 498, 1078])
    layer(key + 'Title', [x, 18, 498, 62])
  }
  writeFileSync(
    timeline,
    JSON.stringify({ version: 1, rate: '30', size: [1080, 1200], media, clips }, null, 2) + '\n',
    { flag: 'wx' },
  )
  try {
    project('validate', timeline)
    console.log(project('render', timeline, '-o', movie).frames, 'frames')
  } catch (error) {
    rmSync(timeline)
    throw error
  }
}

async function motion(args, output, movie) {
  const { values, positionals } = parseArgs({
    args,
    allowPositionals: true,
    options: {
      device: { type: 'string', default: 'booted' },
      'base-url': { type: 'string', default: 'exp://127.0.0.1:8097' },
    },
  })
  if (positionals.length !== 1) throw Error(usage)
  const base = new URL(values['base-url'])
  if (base.protocol !== 'exp:' || !base.hostname) throw Error('Use an exp:// URL')
  const stem = output.slice(0, -4)
  available(stem + '.json')
  const modes = ['before', 'after']
  const takes = modes.map((mode) => available(stem + '-' + mode + '.mp4'))
  for (const [index, mode] of modes.entries()) {
    const url = new URL('/--/demo/' + mode, base)
    run('xcrun', ['simctl', 'openurl', values.device, url.href])
    await sleep(1000)
    await main(['capture', takes[index], '--device', values.device, '--seconds', '5'])
  }
  compare(takes, output, movie, ['MOTION OFF', 'MOTION ON'])
}

const asset = (path) => readFileSync(new URL(path, import.meta.url), 'utf8')

function init(demo, sound, flight = false, filmPath) {
  if (filmPath !== undefined && !/\.mp4$/i.test(filmPath)) throw Error('Pass an MP4 file')
  const clip = filmPath && readFileSync(filmPath)
  if (clip) available('Phase.mp4')
  const files = new Map(['motion.blood', 'timeline.blood'].map((name) => ['src/' + name, 'blood/' + name]))
  if (demo) {
    if (sound) {
      if (!/\.wav$/i.test(sound)) throw Error('Pass a WAV file')
      available('hit.wav')
      readFileSync(sound)
    }
    for (const name of ['main.blood', 'timeline_tests.blood']) files.set('src/' + name, 'example/' + name)
    for (const name of ['package.json', 'index.js', 'metro.config.js', 'src/package.blood'])
      files.set(name, 'example/' + name)
  } else if (!existsSync('src/package.blood'))
    throw Error('Run init in a Blood Native app with src/package.blood')
  if (demo && !flight) files.set('src/film_config.blood', 'example/film_config.blood')
  if (flight) {
    for (const name of ['main.blood', 'timeline.blood', 'timeline_tests.blood'])
      files.set('src/' + name, 'flight/' + name)
    for (const name of [
      'index.js', 'film.blood', 'app.json', 'modules/flight/expo-module.config.json',
      'modules/flight/ios/FlightHingeModule.swift', 'modules/flight/ios/FlightHinge.podspec',
    ]) files.set(name, 'flight/' + name)
  }
  if (flight === 'midnight') {
    for (const name of ['main.blood', 'timeline.blood', 'timeline_tests.blood']) files.set('src/' + name, 'midnight/' + name)
    for (const name of ['index.js', 'film.blood', 'face.jpg']) files.set(name, 'midnight/' + name)
  }
  for (const name of files.keys()) available(name)
  mkdirSync('src', { recursive: true })
  if (clip) writeFileSync('Phase.mp4', clip, { flag: 'wx' })
  if (sound) writeFileSync('hit.wav', readFileSync(sound), { flag: 'wx' })
  for (const [name, path] of files) {
    mkdirSync(dirname(name), { recursive: true })
    let data = path.endsWith('.jpg') ? readFileSync(new URL(path, import.meta.url)) : asset(path)
    if (sound && name === 'index.js') data = asset('example/with-sound.js')
    if (clip && name === 'index.js') data += asset('example/film.js')
    if (clip && name === 'src/film_config.blood') data = data.replace('= false', '= true')
    if (name === 'package.json') {
      const manifest = JSON.parse(data)
      if (flight === 'midnight' || clip) manifest.dependencies['expo-asset'] = '~58.0.21'
      if (clip) manifest.dependencies['expo-video'] = '~58.0.14'
      if (sound) manifest.dependencies['expo-audio'] = '~58.0.12'
      data = JSON.stringify(manifest, null, 2) + '\n'
    }
    writeFileSync(name, data, { flag: 'wx' })
  }
}

function mix(movie, sound, code, output) {
  const marks = ['LAUNCH', 'TAP', 'STRIKE', 'LAND'].map((name) => {
    const line = code.split('\n').find((line) => line.startsWith('pub const ' + name + '_MS:'))
    const match = line?.match(/=\s*(\d+(?:\.\d+)?)\s*$/)
    if (!match || Number(match[1]) > 3600000) throw Error('Expected literal millisecond cues in timeline')
    return Math.round(Number(match[1]))
  })
  const inputs = marks.map((ms, i) => '[s' + i + ']adelay=' + ms + ':all=1[a' + i + ']').join(';')
  const graph =
    '[1:a]asplit=4[s0][s1][s2][s3];' +
    inputs +
    ';[a0][a1][a2][a3]amix=inputs=4:normalize=0,alimiter=latency=1,apad[mix]'
  run('ffmpeg', [
    '-v',
    'error',
    '-i',
    movie,
    '-i',
    resolve(sound),
    '-filter_complex',
    graph,
    '-map',
    '0:v',
    '-map',
    '[mix]',
    '-shortest',
    '-c:v',
    'copy',
    '-c:a',
    'aac',
    output,
  ])
}

function film(args) {
  const { values, positionals } = parseArgs({
    args,
    allowPositionals: true,
    options: { painter: { type: 'string' }, sound: { type: 'string' } },
  })
  const [timeline, destination] = positionals
  if (positionals.length !== 2 || !destination.endsWith('.mp4')) throw Error(usage)
  const output = available(resolve(destination))
  if (!process.env.BLOODSHOT_DIR) throw Error('Set BLOODSHOT_DIR to your configured Bloodshot checkout')
  const root = resolve(process.env.BLOODSHOT_DIR)
  const cli = join(root, 'scripts/bloodshot')
  const code = readFileSync(timeline, 'utf8')
  if (!/^namespace app\s/.test(code)) throw Error('Expected namespace app')
  mkdirSync(dirname(output), { recursive: true })
  const painter = values.painter ? readFileSync(values.painter, 'utf8') : asset('film/main.blood')
  if (!/^namespace bloodshot\.native_motion\s/.test(painter))
    throw Error('Expected namespace bloodshot.native_motion')
  const study = join(root, 'src/examples/studies/native_motion')
  mkdirSync(study)
  try {
    writeFileSync(join(study, 'main.blood'), painter)
    writeFileSync(
      join(study, 'timeline.blood'),
      code.replace(/^namespace app/, 'namespace bloodshot.native_motion'),
    )
    const temp = mkdtempSync(join(dirname(output), '.film-'))
    try {
      const file = join(temp, 'film.mp4')
      for (const task of [
        ['verify', 'native_motion'],
        ['render', 'native_motion', file],
      ]) {
        execFileSync(cli, task, { cwd: root, stdio: 'inherit' })
      }
      if (values.sound) {
        const mixed = join(temp, 'mix.mp4')
        mix(file, values.sound, code, mixed)
        linkSync(mixed, output)
      } else linkSync(file, output)
    } finally {
      rmSync(temp, { recursive: true, force: true })
    }
  } finally {
    rmSync(study, { recursive: true, force: true })
  }
  console.log(output)
}

async function main([command, ...args]) {
  if (command === 'midnight' && !args.length) return init(true, undefined, 'midnight')
  if (command === 'flight' && !args.length) return init(true, undefined, true)
  if (command === 'render') return film(args)
  if (command === 'demo') {
    const { values } = parseArgs({ args, options: { sound: { type: 'string' }, film: { type: 'string' } } })
    return init(true, values.sound, false, values.film)
  }
  if (command === 'init' && !args.length) return init(false)
  if (command === '--help' || command === 'help') return console.log(usage)
  if (!args.length && command === 'opencode') {
    mkdirSync('.opencode/commands', { recursive: true })
    return writeFileSync('.opencode/commands/motion.md', asset('opencode.md'), { flag: 'wx' })
  }
  if (!(command === 'motion' || command === 'capture' || (command === 'compare' && args.length === 3)))
    throw Error(usage)
  const path = args[command === 'compare' ? 2 : 0]
  if (!path?.endsWith('.mp4')) throw Error(usage)
  const output = available(resolve(path))
  mkdirSync(dirname(output), { recursive: true })
  const temp = mkdtempSync(join(dirname(output), '.demo-'))
  const movie = join(temp, 'video.mp4')
  try {
    if (command === 'capture') await capture(args, temp, movie)
    else if (command === 'motion') await motion(args, output, movie)
    else compare(args, output, movie)
    linkSync(movie, output)
    console.log(output)
  } finally {
    rmSync(temp, { recursive: true, force: true })
  }
}

main(process.argv.slice(2)).catch((error) => {
  console.error(error.stdout || error.message)
  process.exitCode = 1
})
