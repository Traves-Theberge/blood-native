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
assert.doesNotMatch(page, /<iframe|app\.wasm/i)
for (const os of ['ios','android']) {
  for (const name of ['springs','style','counter']) {
    assert.ok(page.includes('data-device="' + os + '"'))
    assert.ok(page.includes('data-example="' + name + '"'))
    const shot = readFileSync('dist/screens/' + os + '-' + name + '.png')
    assert.equal(shot.readUInt32BE(0), 0x89504e47)
    assert.ok(shot.readUInt32BE(16) >= 1080)
  }
}
const {prefersMarkdown} = await import('./worker.mjs')
assert.equal(prefersMarkdown('*/*'),false)
assert.equal(prefersMarkdown('text/markdown'),true)
assert.equal(prefersMarkdown('text/markdown;q=0'),false)
assert.equal(prefersMarkdown('text/html, text/markdown'),false)
assert.equal(prefersMarkdown('text/html;q=0.4, text/markdown'),true)
assert.match(page,/rel="canonical" href="https:\/\/blood-native\.org\/"/)
assert.equal(JSON.parse(page.match(/application\/ld\+json">([^<]+)/)[1])['@type'],'TechArticle')
assert.ok(read('robots.txt').includes('https://blood-native.org/sitemap.xml'))
assert.ok(read('sitemap.xml').includes('<loc>https://blood-native.org/</loc>'))
assert.ok(read('llms.txt').includes('https://blood-native.org/index.md'))
assert.ok(read('index.md').includes('## Motion'))
const metadata = JSON.parse(page.match(/application\/ld\+json">([^<]+)/)[1])
assert.ok(page.includes('<time datetime="' + metadata.dateModified + '">'))
const {default:worker} = await import('./worker.mjs')
for (const host of ['http://blood-native.org','http://www.blood-native.org','https://www.blood-native.org']) {
  const redirect = await worker.fetch(new Request(host + '/index.md?ref=docs'),{})
  assert.equal(redirect.status,308)
  assert.equal(redirect.headers.get('Location'),'https://blood-native.org/index.md?ref=docs')
}
assert.doesNotMatch(read('index.md'),/\]\(\.\.?\//)
assert.ok(read('index.md').includes('/tree/main/examples/calendar)'))
assert.ok(read('index.md').includes('/blob/main/blood/native/style.blood)'))
assert.deepEqual([...page.matchAll(/href="#(guide-[^"]+|questions)"/g)].map(m => m[1]),sections.filter(id => id.startsWith('guide-') || id === 'questions'))
const image = readFileSync('dist/plasma-docs.png')
for (const tag of ['property="og:image"', 'name="twitter:image"']) {
  assert.ok(page.includes(tag + ' content="https://blood-native.org/plasma-docs.png"'))
}
for (const [key, offset] of [['width',16], ['height',20]]) {
  assert.ok(page.includes(`property="og:image:${key}" content="${image.readUInt32BE(offset)}"`))
}
