export function motionService(play = () => {}) {
  return {
    hit(index) {
      return play(index)
    },
    addListener(event, send) {
      if (event !== 'clock') throw Error('Unknown motion event')
      const start = performance.now()
      let stopped = false
      let frame
      function tick() {
        if (stopped) return
        frame = requestAnimationFrame(tick)
        send({ ms: performance.now() - start })
      }
      frame = requestAnimationFrame(tick)
      return {
        remove() {
          stopped = true
          cancelAnimationFrame(frame)
        },
      }
    },
  }
}
