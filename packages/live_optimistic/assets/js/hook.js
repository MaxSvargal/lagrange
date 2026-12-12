// A press drawn at once across its group and settled on the server's
// `{ok, value?}` reply. `LiveOptimistic`'s helpers write the attributes read here.
import { createOptimistic } from "./optimistic.js"
import { createOutbox } from "./outbox.js"

const groups = new Map()
const outbox = createOutbox()
const shownNotices = new Set()
let hiddenAt = -Infinity

document.addEventListener("visibilitychange", () => {
  if (document.hidden) { hiddenAt = performance.now() }
})

window.addEventListener("beforeunload", (event) => {
  if (outbox.size() > 0) { event.preventDefault() }
})

function groupOf(name) {
  if (!groups.has(name)) { groups.set(name, { members: new Set(), model: null, pending: new Map(), busy: false }) }
  return groups.get(name)
}

function isDrawnOn(el) {
  const { optimisticAttribute: attribute, optimisticCurrent: current } = el.dataset
  return (current !== undefined && el.hasAttribute("aria-current")) ||
    (Boolean(attribute) && el.getAttribute(attribute) === "true")
}

function confirmedOf(group, pressed) {
  for (const { el } of group.members) {
    if (el.dataset.optimisticText !== undefined) { return el.textContent }
    if (el === pressed && el.dataset.optimisticAttribute === "checked") {
      return el.checked ? "" : el.dataset.optimisticValue
    }
    if (isDrawnOn(el)) { return el.dataset.optimisticValue }
  }
  return ""
}

function draw(group, shown, busy) {
  for (const { el } of group.members) {
    const { optimisticAttribute: attribute, optimisticValue: value, optimisticText: text, optimisticCurrent: current } = el.dataset
    const on = shown === value

    if (text !== undefined) { el.textContent = shown }
    if (attribute === "checked") {
      el.checked = on
    } else if (attribute) {
      el.setAttribute(attribute, on ? "true" : "false")
    }
    if (current !== undefined) {
      if (on) { el.setAttribute("aria-current", "page") } else { el.removeAttribute("aria-current") }
    }

    if (busy && (on || value === undefined)) { el.setAttribute("aria-busy", "true") } else { el.removeAttribute("aria-busy") }
  }
}

function reportOf(el) {
  const event = el.dataset.optimisticEvent
  const listed = document.querySelector("[data-optimistic-painted]")?.dataset.optimisticPainted.split(" ").includes(event)
  return listed && !document.hidden ? { event, at: performance.now() } : null
}

function standingIn() {
  const shown = {}
  for (const el of document.querySelectorAll("[data-optimistic-stand-in]")) {
    if (Number(getComputedStyle(el).opacity) > 0) { shown[el.dataset.optimisticStandIn] = true }
  }
  return shown
}

function payloadOf(el) {
  const payload = {}
  for (const name of el.getAttributeNames()) {
    if (name.startsWith("phx-value-")) { payload[name.slice("phx-value-".length)] = el.getAttribute(name) }
  }
  const unchecked = ["checkbox", "radio"].includes(el.type) && !el.checked
  if (el.value !== undefined && !unchecked) { payload.value = el.value }
  return payload
}

function formPayloadOf(form) {
  const payload = {}
  for (const [name, value] of new FormData(form)) { nest(payload, name, value) }
  return payload
}

function nest(into, name, value) {
  const path = name.replaceAll("]", "").split("[")
  const last = path.pop()
  const listed = last === "" ? path.pop() : null
  const owner = path.reduce((at, key) => (at[key] ??= {}), into)
  if (listed) { (owner[listed] ??= []).push(value) } else { owner[last] = value }
}

function showNotice(notice) {
  if (!notice) { return }
  notice.hidden = false
  notice.classList.remove("hidden")
  shownNotices.add(notice)
}

function showRefusal(reason) {
  const notice = document.querySelector("[data-optimistic-refusal]")
  if (!notice) { return }
  if (typeof reason === "string" && reason !== "") { notice.textContent = reason }
  showNotice(notice)
}

function hideNotices() {
  for (const notice of shownNotices) {
    notice.hidden = true
    notice.classList.add("hidden")
  }
  shownNotices.clear()
}

export default {
  mounted() {
    this.join()
    if (this.el.dataset.optimisticEvent) {
      this.onPress = (event) => this.press(event)
      this.el.addEventListener(this.el.dataset.optimisticOn || "click", this.onPress)
    }
  },

  updated() {
    if (this.el.dataset.optimisticGroup !== this.groupName) {
      this.leave()
      this.join()
    }
    const { model, pending } = this.group
    if (model && pending.size > 0) { draw(this.group, model.shown(), this.group.busy) }
  },

  reconnected() {
    hideNotices()
    for (const token of [...this.group.pending.keys()]) {
      if (!outbox.holds(this.group, token)) { this.settle(token, "refused") }
    }
    outbox.replay()
  },

  destroyed() {
    this.gone = true
    if (this.onPress) { this.el.removeEventListener(this.el.dataset.optimisticOn || "click", this.onPress) }
    this.leave()
  },

  join() {
    this.groupName = this.el.dataset.optimisticGroup
    this.group = groupOf(this.groupName)
    this.group.members.add(this)
  },

  leave() {
    this.group.members.delete(this)
    if (this.group.members.size === 0 && this.group.pending.size === 0) { groups.delete(this.groupName) }
  },

  press(event) {
    const nested = event.target?.closest?.("[phx-click], [data-client-toggle], a[href]")
    if (nested && nested !== this.el && this.el.contains(nested)) { return }
    event.stopPropagation()
    if (this.el.dataset.optimisticOn === "submit") { event.preventDefault() }

    const offline = Boolean(this.el.closest(".phx-client-error")) || !this.liveSocket.isConnected()
    if (offline && !this.queues()) { return this.decline() }

    const group = this.group
    if (!group.model) {
      group.model = createOptimistic({ initial: confirmedOf(group, this.el), show: () => {} })
    }
    const before = group.model.shown()
    const next = this.nextValue(before)
    const payload = this.payload(next)
    const token = group.model.press(next)
    group.pending.set(token, this)
    if (next !== before) {
      group.busy = true
      group.report = offline ? null : reportOf(this.el)
    }
    draw(group, group.model.shown(), group.busy)
    if (this.el.dataset.optimisticExec) { this.js().exec(this.el.dataset.optimisticExec) }

    if (offline) { return this.queue(token, payload) }
    this.push(payload).then((reply) => this.answer(token, reply), () => this.answer(token, null))
  },

  queues() {
    return window.isSecureContext && this.el.dataset.optimisticOffline !== "decline" &&
      document.querySelector("[data-optimistic-shell]") !== null
  },

  queue(token, payload) {
    payload.optimistic_key = crypto.randomUUID()
    this.el.setAttribute("data-optimistic-queued", "true")
    outbox.add({
      group: this.group,
      token,
      send: () => (this.gone ? Promise.reject(new Error("the pressed element left")) : this.push(payload)),
      done: (reply) => this.answer(token, reply)
    })
  },

  answer(token, reply) {
    if (reply && reply.ok === true) {
      this.settle(token, "accepted", reply.value)
    } else {
      this.settle(token, "refused")
      showRefusal(reply && reply.reason)
    }
    if (![...this.group.pending.keys()].some((pending) => outbox.holds(this.group, pending))) {
      this.el.removeAttribute("data-optimistic-queued")
    }
  },

  nextValue(shown) {
    const { optimisticValue: value, optimisticToggle: toggle, optimisticInput: input, optimisticAttribute: attribute } = this.el.dataset
    if (input) { return this.el.elements[input].value }
    if (attribute === "checked") { return this.el.checked ? value : "" }
    return toggle !== undefined && shown === value ? "" : value
  },

  payload(next) {
    const { optimisticInput: input, optimisticStateKey: stateKey, optimisticValue: value } = this.el.dataset
    const payload = input ? formPayloadOf(this.el) : payloadOf(this.el)
    if (stateKey) { payload[stateKey] = next === value }
    return payload
  },

  push(payload) {
    const name = this.el.dataset.optimisticEvent
    const target = this.el.getAttribute("phx-target")
    if (!target) { return this.pushEvent(name, payload) }
    return this.pushEventTo(target, name, payload).then(([first]) => {
      if (first?.status === "fulfilled") { return first.value.reply }
      throw first?.reason ?? new Error("no target answered")
    })
  },

  decline() {
    const { optimisticDeclined: declined, optimisticRefused: refused } = this.el.dataset
    if (refused) { this.js().exec(refused) }
    showNotice(declined ? document.getElementById(declined) : document.querySelector("[data-optimistic-notice]"))
  },

  settle(token, outcome, value) {
    const group = this.group
    if (!group.pending.delete(token) || !group.model) { return }
    group.model.settle(token, outcome, value)
    const settled = group.pending.size === 0
    const report = settled && outcome === "accepted" && group.busy ? group.report : null
    const shown = report ? standingIn() : null
    if (settled) {
      group.busy = false
      group.report = null
    }
    draw(group, group.model.shown(), group.busy)
    if (settled) { group.model = null }
    if (report) { this.reportPaint(report, shown) }
    if (outcome === "refused" && this.el.dataset.optimisticRefused) { this.js().exec(this.el.dataset.optimisticRefused) }
  },

  reportPaint({ event, at }, shown) {
    requestAnimationFrame(() => requestAnimationFrame(() => {
      if (hiddenAt >= at) { return }
      const duration = Math.round(performance.now() - at)
      this.pushEvent("interaction_painted", { ...shown, event, duration }).catch(() => {})
    }))
  }
}
