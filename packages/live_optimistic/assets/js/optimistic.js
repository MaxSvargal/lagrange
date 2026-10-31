// A press shown at once, reconciled with the server's answer.
export function createOptimistic({ initial, show }) {
  let confirmed = initial
  let presses = []
  let next = 0
  let drawn = initial

  const redraw = () => {
    const value = presses.length ? presses[presses.length - 1].value : confirmed
    if (value !== drawn) {
      drawn = value
      show(value)
    }
  }

  return {
    press(value) {
      const token = ++next
      presses.push({ token, value })
      redraw()
      return token
    },
    settle(token, outcome, value) {
      const at = presses.findIndex((p) => p.token === token)
      if (at === -1) { return }
      if (outcome === "refused") {
        presses.splice(at, 1)
      } else {
        confirmed = value === undefined ? presses[at].value : value
        presses = presses.slice(at + 1)
      }
      redraw()
    },
    shown: () => drawn,
    pending: () => presses.length > 0
  }
}
