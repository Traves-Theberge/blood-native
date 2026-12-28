const {readFileSync, mkdirSync, writeFileSync} = require('node:fs')
const {join} = require('node:path')
const {createHash} = require('node:crypto')
const {stripTypeScriptTypes} = require('node:module')
const read = name => readFileSync(join(__dirname, name))
const { execFileSync } = require('node:child_process')
const { existsSync, renameSync, unlinkSync } = require('node:fs')
const revision = '8b1bc3813c07cb491d86aebfea9687aebc744663'
const cache = join(__dirname, '.build')
mkdirSync(cache, {recursive: true})

function load(path, digest) {
  const file = join(cache, digest + '.wasm')
  const verified = data => createHash('sha256').update(data).digest('hex') === digest
  if (existsSync(file)) {
    const data = readFileSync(file)
    if (verified(data)) return data
  }
  const url = 'https://raw.githubusercontent.com/anomalyco/blood/' + revision + '/site/' + path
  const data = execFileSync('curl', ['-q', '--proto', '=https', '-fsS', '--max-time', '30', '--retry', '2', url])
  if (!verified(data)) throw Error('Unexpected Blood artifact: ' + path)
  const tmp = file + '.' + process.pid
  writeFileSync(tmp, data, {flag: 'wx'})
  try { renameSync(tmp, file) } finally { if (existsSync(tmp)) unlinkSync(tmp) }
  return data
}

const wasm = load('wasm-bin/airlock.wasm', '8ad666363942db4773267d183b9c12ec6dc11fbb2f6ef12dc2409477f06a8423')
const voice = load('vendor/landing-base/public/wasm/blood_sfx.wasm', 'eff336fd79c0bf405e78be751fc9ea9fb724d97b426a050f1f0774118f5ba6ba')
const source = read('Finale.tsx.txt').toString()
const start = source.indexOf('const width = 896')
const end = source.indexOf('export function Finale()')
if (start < 0 || end <= start) throw Error('Missing Blood exhibit')
const renderer = stripTypeScriptTypes(source.slice(start, end))
const input = 'const u = (e.clientX-box.left)*width/box.width\n    const v = (e.clientY-box.top)*height/box.height'
if (!renderer.includes(input)) throw Error('Unexpected Liquid touch mapping')
const mobile = renderer.replace(input, `const portrait = box.height >= box.width
    const xRatio = (e.clientX-box.left)/box.width
    const yRatio = (e.clientY-box.top)/box.height
    const u = width * (portrait ? yRatio : xRatio)
    const v = height * (portrait ? 1 - xRatio : yRatio)`)
const html = read('surface.html').toString()
  .replace('__VOICE__', voice.toString('base64'))
  .replace('__BUFFER__', () => stripTypeScriptTypes(read('drop.ts.txt').toString()))
  .replace('__WASM__', wasm.toString('base64'))
  .replace('__RENDERER__', () => mobile)

writeFileSync(join(__dirname, '.build/module.js'), 'module.exports = ' + JSON.stringify(html))
