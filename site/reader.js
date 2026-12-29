const one = selector => document.querySelector(selector)
const all = selector => [...document.querySelectorAll(selector)]
const phone = one('.phone')
const capture = one('.phone img')
const menu = one('#menu')
const nav = one('nav')
const dialog = one('dialog')
const query = one('input')
const topics = all('nav a[href^="#"]').map(link => ({ link, section: one(link.hash) }))
const tab = (type, button) => all(`[data-${type}]`).forEach(item => item.setAttribute('aria-pressed', item === button))

function openMenu(open) {
  nav.classList.toggle('open', open)
  menu.setAttribute('aria-expanded', open)
}
menu.onclick = () => openMenu(!nav.classList.contains('open'))
nav.onclick = () => openMenu(false)
function active() {
  const current = topics.filter(t => t.section.getBoundingClientRect().top <= 125).pop() || topics[0]
  if (current.link.hasAttribute('aria-current')) return
  nav.querySelector('[aria-current]')?.removeAttribute('aria-current')
  current.link.setAttribute('aria-current','location')
  if (nav.clientHeight) {
    const y = current.link.offsetTop - nav.scrollTop
    if (y < 0 || y > nav.clientHeight - 50) nav.scrollTop = current.link.offsetTop - 80
  }
}
window.addEventListener('scroll',active,{passive:true})
active()
const descriptions = {
  springs: 'A red ball traces a bouncing path.',
  style: 'A red shape with its radius and rotation settings.',
  counter: 'A counter at zero with Less and More buttons.',
}
for (const button of all('[data-example],[data-device]')) {
  button.onclick = () => {
    tab(button.dataset.device ? 'device' : 'example',button)
    const example = one('[data-example][aria-pressed="true"]')
    const platform = one('[data-device][aria-pressed="true"]')
    const id = example.dataset.example
    phone.dataset.platform = platform.dataset.device
    capture.src = 'screens/' + platform.dataset.device + '-' + id + '.png'
    capture.alt = example.textContent + ' on ' + platform.textContent + '. ' + descriptions[id]
    one('#preview small').textContent = platform.dataset.device === 'ios' ? 'iOS Simulator screenshot' : 'Android emulator screenshot'
  }
}
for (const button of all('[data-copy]')) {
  button.onclick = async () => {
    const code = button.closest('.snippet').querySelector('code')
    try {
      await navigator.clipboard.writeText(code.textContent)
      button.textContent = 'Copied'
    } catch {
      window.getSelection().selectAllChildren(code)
      button.textContent = 'Selected'
    }
    setTimeout(() => button.textContent = 'Copy',1600)
  }
}
function results() {
  const list = one('#matches')
  list.replaceChildren()
  const term = query.value.toLowerCase().trim()
  const priority = topic => topic.link.textContent.toLowerCase().includes(term) ? 0 : 1
  for (const {link,section} of [...topics].sort((a,b) => priority(a) - priority(b))) {
    if (!(link.textContent + ' ' + section.textContent).toLowerCase().includes(term)) continue
    const item = document.createElement('a')
    item.href = link.hash
    item.textContent = section.querySelector('h1,h2').textContent
    item.onclick = () => { dialog.close(); openMenu(false) }
    list.append(item)
  }
  if (!list.childElementCount) list.textContent = 'No matching sections.'
  list.scrollTop = 0
}
query.oninput = results
query.onkeydown = e => {
  if (e.key === 'Enter') { e.preventDefault(); one('#matches a')?.click() }
}
one('#search').onclick = () => {
  query.value = ''
  results()
  dialog.showModal()
  query.focus()
}
document.addEventListener('keydown',e => {
  if (e.key === 'Escape') openMenu(false)
  if (e.key === '/' && !dialog.open && !e.metaKey && !e.ctrlKey) {
    e.preventDefault()
    one('#search').click()
  }
})
