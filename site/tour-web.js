import { services } from './runtime.js'

services.add('fonts', {
  async load() {
    await document.fonts.load('44px Anton')
    return false
  },
})
services.add('heart', {
  addListener(_, run) {
    let beats = 0
    const timer = setInterval(() => run(++beats), 800)
    return { remove: () => clearInterval(timer) }
  },
})
