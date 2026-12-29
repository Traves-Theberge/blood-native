import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import MarkdownIt from 'markdown-it'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const read = file => readFileSync(file, 'utf8')
const out = 'dist/'
mkdirSync(out, { recursive: true })
for (const name of ['counter','tour']) {
  execFileSync(process.execPath, ['../packages/blood-native/bin/blood-native.mjs', 'export', out + name, '--project', '../examples/' + name], { stdio: 'inherit' })
  const file = out + name + '/index.html'
  const screen = '<style>@font-face{font-family:Anton;src:url(../Anton.ttf)}:root{color-scheme:dark;--inset-top:52;--inset-bottom:28}</style>'
  writeFileSync(file,read(file).replace('</head>', screen + '</head>'))
}
for (const file of ['Anton.ttf','Anton-OFL.txt']) copyFileSync('../examples/tour/assets/' + file, out + file)
copyFileSync('tour-web.js', out + 'tour/index.js')
const fonts = 'node_modules/@fontsource-variable/jetbrains-mono/'
copyFileSync(fonts + 'files/jetbrains-mono-latin-wght-normal.woff2', out + 'mono.woff2')
copyFileSync(fonts + 'LICENSE', out + 'font-license.txt')
for (const file of ['screen.css','reader.js','../assets/logo-drip-dark.svg','../assets/mark-dark.svg']) {
  copyFileSync(file, out + file.split('/').pop())
}

const repo = 'https://github.com/erkamyaman/blood-native/'
const md = new MarkdownIt()
const escape = md.utils.escapeHtml
const sourceLink = href => {
  const view = /\.[\w-]+$/.test(href.split(/[?#]/)[0]) ? 'blob' : 'tree'
  return new URL(href, repo + view + '/main/docs/').href
}
md.renderer.rules.link_open = (tokens,i,options,env,self) => {
  const token = tokens[i]
  const href = token.attrGet('href')
  if (href.startsWith('#')) token.attrSet('href', '#guide-' + href.slice(1))
  else if (!/^[a-z]+:/i.test(href)) token.attrSet('href', sourceLink(href))
  return self.renderToken(tokens,i,options)
}
md.renderer.rules.fence = (tokens, i) => {
  const {content, info} = tokens[i]
  const code = escape(content.trimEnd()).replace(/(&quot;.*?&quot;|\b(?:pub|fn|let|mut|if|else|struct|enum|match|namespace|move|test|assert|const|import|return)\b)/g, word => word.startsWith('&') ? '<i>' + word + '</i>' : '<b>' + word + '</b>')
  return `<div class="snippet"><div>${escape(info || 'code')}<button data-copy>Copy</button></div><pre tabindex="0"><code>${code}</code></pre></div>`
}
const pages = read('../docs/GUIDE.md').replace(/<!--[\s\S]*?-->/g,'').split(/^## /m).slice(1)
const slug = s => s.toLowerCase().replace(/[^a-z0-9 ]/g,'').replaceAll(' ','-')
const links = []
const sections = pages.map(page => {
  const title = page.split('\n')[0].trim()
  const id = 'guide-' + slug(title)
  links.push(`<a href="#${id}">${escape(title)}</a>`)
  return `<section id="${id}"><h2>${escape(title)}</h2>${md.render(page.slice(title.length))}</section>`
})
const guide = read('index.html')
  .replace('GUIDE_LINKS',links.join(''))
  .replace('GUIDE_BODY',() => sections.join(''))
  .replace('QUESTIONS',() => md.render(read('questions.md')))
  .replace('START',() => md.render(read('start.md')))
writeFileSync(out + 'index.html', guide)

for (const file of ['social.png', 'plasma-docs.png']) copyFileSync('../assets/social.png',out+file)
const origin = 'https://blood-native.org'
const full = [
  '# Blood Native', 'Source: ' + origin + '/', read('questions.md'), 'Updated 29 December 2026.', read('start.md'),
  '## Run it with Expo\n\nInstall the [build tools](' + repo + '#readme). Run `npx blood-native doctor`, then `npx blood-native new my-app`. In my-app run `npx expo start`.',
  ...pages.map(p => '## ' + p.replace(/\]\((\.{0,2}\/?[\w./-]+(?:#[\w-]+)?)\)/g,(_,href) => '](' + sourceLink(href) + ')'))
].join('\n\n')
writeFileSync(out+'index.md',full)
writeFileSync(out+'llms.txt',`# Blood Native

> Build native iOS and Android apps in Blood using Plasma or Expo.

## Documentation

- [Guide](${origin}/index.md): Setup, examples, controls, layout, testing and debugging.
- [Interactive examples](${origin}/): Tour and Counter running in WebAssembly.
- [Source](${repo}): Code, supported platforms and limitations.
`)
writeFileSync(out+'robots.txt','User-agent: *\nAllow: /\nSitemap: '+origin+'/sitemap.xml\n')
writeFileSync(out+'sitemap.xml','<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>'+origin+'/</loc></url></urlset>\n')
