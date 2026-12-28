import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const read = path => readFileSync('dist/' + path, 'utf8')
const page = read('index.html')
const sections = [...page.matchAll(/<section id="([^"]+)"/g)].map(match => match[1])
assert.equal(new Set(sections).size, sections.length)
assert.ok(sections.includes('guide-motion'))
for (const [,anchor] of page.matchAll(/href="#([^"]+)"/g)) {
  assert.ok(sections.includes(anchor), 'Missing section ' + anchor)
}
for (const section of sections) assert.ok(page.includes('href="#' + section + '"'))
for (const name of ['counter','tour']) {
  assert.ok(WebAssembly.validate(readFileSync('dist/' + name + '/app.wasm')))
  assert.ok(read(name + '/index.html').includes('runtime.js'))
}
assert.doesNotMatch(read('tour/index.js'), /react-native|expo-font/)
