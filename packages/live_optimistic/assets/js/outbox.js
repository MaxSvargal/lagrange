// Presses made while disconnected, sent in press order on reconnect, each
// after the previous reply (web-shell/FR-1959). An entry is
// { group, token, send: () => Promise<reply>, done: (reply | null) => void }.
export function createOutbox() {
  let entries = []
  let running = null

  async function drain() {
    while (entries.length > 0) {
      const entry = entries[0]
      let reply = null
      try { reply = await entry.send() } catch { reply = null }
      entries = entries.slice(1)
      entry.done(reply)
    }
  }

  return {
    add(entry) { entries.push(entry) },
    holds: (group, token) => entries.some((entry) => entry.group === group && entry.token === token),
    size: () => entries.length,
    replay() {
      running ??= drain().finally(() => { running = null })
      return running
    }
  }
}
