// The editor: hover and selection, keyboard traversal, and the gestures, all
// turned into ops that go through the adapter and into one history.
import { createOverlay } from "./overlay.js"
import { createDomHost } from "./dom.js"
import { createHistory } from "./history.js"
import * as ops from "./ops.js"
import { read } from "./segments.js"
import { createDrag } from "./gestures/drag.js"
import { createResize } from "./gestures/resize.js"
import { createText, bearsText, mixed, inline } from "./gestures/text.js"
import { createFiles } from "./gestures/files.js"

const BLOCKED = ["mousedown", "mouseup", "click", "auxclick", "dblclick", "contextmenu", "touchstart", "touchend", "submit"]

export const OP_EVENT = "canvas-editor:op"

export function createEditor({ document: doc, adapter, notify = null }) {
  const view = doc.defaultView
  const host = createDomHost(adapter)
  const history = createHistory()
  let attached = false
  let focusable = false
  let hovered = null
  let pointed = null
  let selected = null
  let selectedAddress = null
  let group = []
  let frame = null
  const pendings = new Map()
  const drafts = new Map()
  let prompting = null

  const overlay = createOverlay(doc, { onHandle: (name, event) => resize.start(name, event) })

  // An answer the person must read goes to `notify` when the host draws it
  // where it is seen; the frame's own notice is the fallback.
  const say = (text) => { if (notify) { notify(text) } else { overlay.notice(text) } }

  const ours = (node) => node === overlay.host || (node && overlay.host.contains(node))

  const editable = (el) =>
    Boolean(el) && el.nodeType === 1 && !ours(el) && el !== doc.documentElement &&
    el.localName !== "head" && !(doc.head && doc.head.contains(el)) && adapter.address(el) != null

  const allowed = (check, el) => {
    if (typeof check !== "function") { return true }
    const answer = check(el)
    if (answer === true || answer == null) { return true }
    say(answer.instruction || String(answer))
    return false
  }

  const quiet = (check, el) => {
    if (typeof check !== "function") { return true }
    const answer = check(el)
    return answer === true || answer == null
  }

  const label = (el) => (adapter.label ? adapter.label(el) : el.localName)

  const emit = (detail) => {
    try { doc.dispatchEvent(new view.CustomEvent(OP_EVENT, { detail })) } catch (_closed) {}
  }

  // ── drawing ────────────────────────────────────────────────────────────────

  const resized = new view.ResizeObserver(() => schedule())
  const mutated = new view.MutationObserver((records) => {
    if (records.every((r) => ours(r.target))) { return }
    schedule()
  })

  const schedule = () => {
    if (frame !== null || !attached) { return }
    frame = view.requestAnimationFrame(draw)
  }

  const rectOf = (el) => {
    const r = el.getBoundingClientRect()
    return { left: r.left, top: r.top, width: r.width, height: r.height }
  }

  const draw = () => {
    frame = null
    if (!attached) { return }
    if (selected && !selected.isConnected) {
      const again = selectedAddress != null ? adapter.resolve(selectedAddress)[0] : null
      if (again) { follow(again) } else { select(null) }
    }
    if (group.some((el) => !el.isConnected)) { group = group.filter((el) => el.isConnected); report() }
    if (hovered && (!hovered.isConnected || hovered === selected)) { hovered = hovered.isConnected ? hovered : null }
    const showHover = hovered && hovered !== selected && !drag.active() && !resize.active()
    overlay.hover(showHover ? rectOf(hovered) : null, showHover ? label(hovered) : null, showHover ? adapter.address(hovered) : null)
    const barred = selected && group.length === 0 && !drag.active() && !resize.active()
    if (prompting && (!barred || prompting.el !== selected || text.active())) { overlay.prompt(null) }
    overlay.toolbar(barred ? {
      rect: rectOf(selected),
      label: label(selected),
      editing: text.active(),
      actions: text.active() ? [] : offered(selected),
      can: {
        text: textBearing(selected) && quiet(adapter.canEditText, selected),
        parent: Boolean(parentOf(selected)) && editable(parentOf(selected)),
        duplicate: selected !== doc.body && quiet(adapter.canMove, selected),
        remove: selected !== doc.body && quiet(adapter.canRemove, selected)
      }
    } : null)
    overlay.select(selected ? rectOf(selected) : null, selected ? label(selected) : null, selectedAddress,
      { resizable: Boolean(selected) && group.length === 0 && selected !== doc.body && !text.active() })
    overlay.group(group.map(rectOf))
    overlay.pending([...pendings].flatMap(([address, label]) => {
      const el = adapter.resolve(address)[0]
      return el && el.isConnected ? [{ address, label, rect: rectOf(el) }] : []
    }))
  }

  const follow = (el) => {
    resized.disconnect()
    selected = el
    if (el) { resized.observe(el) }
  }

  // ── selection ──────────────────────────────────────────────────────────────

  const members = () => (selected ? [...group, selected] : [])

  const report = () => { if (adapter.selected) { adapter.selected(selected, members()) } }

  function select(el, { silent = false, keep = false } = {}) {
    if (el && !editable(el)) { return }
    if (text.active() && text.element() !== el) { text.commit() }
    if (!keep) { group = [] }
    follow(el)
    selectedAddress = el ? adapter.address(el) : null
    if (!silent) { report() }
    schedule()
  }

  // Shift adds an element to the selection, or takes one out of it.
  const toggle = (el) => {
    if (!selected) { select(el); return }
    if (el === selected) {
      if (group.length === 0) { return }
      const next = group.pop()
      select(next, { keep: true })
      return
    }
    if (group.includes(el)) {
      group = group.filter((each) => each !== el)
      report()
      schedule()
      return
    }
    if (el === doc.body || selected === doc.body) { select(el); return }
    group = [...group, selected].filter((each) => !each.contains(el) && !el.contains(each))
    select(el, { keep: true })
  }

  const walk = (step) => {
    if (!selected) { return }
    let next = step(selected)
    while (next && !editable(next)) { next = step(next) }
    if (next) { select(next) }
  }

  const firstChild = (el) => el.firstElementChild
  const parentOf = (el) => (el === doc.body ? null : el.parentElement)
  const nextOf = (el) => el.nextElementSibling
  const previousOf = (el) => el.previousElementSibling

  const textBearing = (el) => el !== doc.body && bearsText(el)

  // The sentence an element sits in: a press on a styled word means the
  // heading around it.
  const sentence = (el) => {
    let at = el
    while (at && inline(at) && at.parentElement && editable(at.parentElement) &&
      textBearing(at.parentElement) && mixed(at.parentElement)) { at = at.parentElement }
    return at
  }

  // ── performing ops ─────────────────────────────────────────────────────────

  const settle = async (entry, promise, { undoable = true } = {}) => {
    let answer
    try { answer = await promise } catch (error) { answer = { instruction: String(error && error.message ? error.message : error) } }
    if (answer && answer.instruction) {
      say(answer.instruction)
      if (undoable) {
        history.discard(entry)
        emit({ kind: "discard", of: entry.op.kind })
      }
      return answer
    }
    if (answer && answer.head !== undefined) { entry.head = answer.head }
    if (answer && answer.made !== undefined && entry.made !== undefined) {
      entry.made = answer.made
    }
    return answer
  }

  // Applies `op` (unless `applied`), records it as one step and sends it.
  const perform = (op, { before, applied = false, element, group: step } = {}) => {
    const captured = before !== undefined ? before : ops.capture(op, host)
    let made
    let node
    if (!applied) {
      const result = ops.apply(op, host)
      if (!result.ok) { say(`Cannot ${op.kind} this element`); return null }
      made = result.made
      node = result.node
    } else if (ops.SHARED.includes(op.kind)) {
      ops.apply(op, host)
    }
    const entry = { op: ops.plain(op), before: captured, made, group: step }
    history.record(entry)
    const plainOp = ops.plain(op)
    emit(plainOp)
    schedule()
    entry.pending = settle(entry, adapter.commit(plainOp, { element, node, entry }))
    return { entry, node }
  }

  // A step's writes go out in order: its reversal waits for the seq the write
  // before it was answered with.
  const after = (entry, send) => {
    const prior = entry.pending
    entry.pending = Promise.resolve(prior).then(() => settle(entry, send(), { undoable: false }))
    return entry.pending
  }

  const undoOne = (entry) => {
    if (entry.before) { ops.apply(ops.invert(entry.op, entry.before, entry.made), host) }
    emit({ kind: "undo", of: entry.op.kind })
    schedule()
    return after(entry, () => (entry.head === undefined ? null : adapter.revert(entry)))
  }

  const redoOne = (entry) => {
    entry.before = ops.capture(entry.op, host) || entry.before
    const result = ops.apply(entry.op, host)
    if ((entry.op.kind === "duplicate" || entry.op.kind === "image") && result.node && adapter.copied) {
      adapter.copied(result.node, entry.made)
    }
    emit({ kind: "redo", of: entry.op.kind })
    schedule()
    return after(entry, () => adapter.reapply ? adapter.reapply(entry) : adapter.commit(entry.op, { entry }))
  }

  // The steps one gesture made: `first` and every step under it in `stack`
  // that carries the same group.
  const run = (first, stack, pop) => {
    const steps = [first]
    const top = () => stack()[stack().length - 1]
    while (first.group && top() && top().group === first.group) { steps.push(pop()) }
    return steps
  }

  const undo = () => {
    const entry = history.undo()
    if (!entry) { return null }
    const answers = run(entry, history.past, history.undo).map(undoOne)
    return answers[answers.length - 1]
  }

  const redo = () => {
    const entry = history.redo()
    if (!entry) { return null }
    const answers = run(entry, history.future, history.redo).map(redoOne)
    return answers[answers.length - 1]
  }

  const removeSelected = () => {
    if (group.length > 0) { removeGroup(); return }
    const el = selected
    if (!el || el === doc.body || !allowed(adapter.canRemove, el)) { return }
    const next = [nextOf(el), previousOf(el), parentOf(el)].find((candidate) => candidate && editable(candidate))
    const address = adapter.address(el)
    select(null)
    if (perform(ops.remove(address), { element: el })) { select(next || null) } else { select(el) }
  }

  const removeGroup = () => {
    const doomed = members().filter((el) => el !== doc.body && allowed(adapter.canRemove, el))
    if (doomed.length === 0) { return }
    const parent = doomed[doomed.length - 1].parentElement
    select(null)
    doomed.forEach((el) => perform(ops.remove(adapter.address(el)), { element: el }))
    let next = parent
    while (next && !editable(next)) { next = next.parentElement }
    select(next && next.isConnected ? next : null)
  }

  const duplicateSelected = () => {
    const el = selected
    if (!el || el === doc.body || !allowed(adapter.canMove, el)) { return }
    const done = perform(ops.duplicate(adapter.address(el)), { element: el })
    if (done && done.node) { select(done.node) }
  }

  // Every mover goes before the first sibling that was at or after the slot,
  // in the order they stand in the document, as one step.
  const moved = (els, slot) => {
    const movers = els.filter((el) => adapter.address(el) != null)
    if (movers.length === 0) { return }
    const step = movers.length > 1 ? {} : undefined
    const before = Array.from(slot.el.children).filter((c) => !movers.includes(c))[slot.index] || null
    for (const el of movers) {
      const rest = Array.from(slot.el.children).filter((c) => c !== el)
      const index = movers.length === 1 ? slot.index : before ? rest.indexOf(before) : rest.length
      perform(ops.move(adapter.address(el), slot.address, index), { element: el, group: step })
    }
  }

  const offset = (entries) => {
    const step = entries.length > 1 ? {} : undefined
    for (const { el, position, before } of entries) {
      perform(ops.resize(adapter.address(el), position), { before: { size: before }, applied: true, element: el, group: step })
    }
  }

  const resizedBy = (el, size, before) => {
    perform(ops.resize(adapter.address(el), size), { before: { size: before }, applied: true, element: el })
  }

  const counting = (el) => {
    const count = adapter.count ? adapter.count(el) : 1
    if (count > 1) { overlay.notice(`This changes ${count} elements`, { hold: true }) }
  }

  const drag = createDrag({
    doc,
    overlay,
    address: (el) => adapter.address(el),
    editable,
    onMove: moved,
    onOffset: offset,
    onStart: counting,
    onEnd: () => { overlay.notice(null); schedule() }
  })

  const resize = createResize({
    doc,
    overlay,
    selected: () => selected,
    onResize: resizedBy,
    onStart: counting,
    onEnd: () => { overlay.notice(null); schedule() }
  })

  const text = createText({
    doc,
    overlay,
    segments: (el) => (adapter.segments ? adapter.segments(el) : read(el.childNodes)),
    ask: (_prompt, done) => overlay.link(done),
    onCommit: (el, after, before) => {
      perform(ops.content(adapter.address(el), after), { before: { segments: before }, applied: true, element: el })
    },
    onEnd: () => { rooted(attached); schedule() }
  })

  // The root takes focus, so keys reach the editor after a reload, except
  // while text is edited: then the focus is the text's.
  const rooted = (on) => {
    if (!focusable) { return }
    if (on) { doc.documentElement.tabIndex = -1 } else { doc.documentElement.removeAttribute("tabindex") }
  }

  const editText = (el) => {
    if (!el || !textBearing(el) || !allowed(adapter.canEditText, el)) { return false }
    if (selected !== el) { select(el) }
    rooted(false)
    text.start(el)
    schedule()
    return true
  }

  // A format chosen with no text selected applies to all of the element's text.
  const formatWhole = (mark) => {
    if (!editText(selected)) { return }
    text.selectAll()
    text.format(mark, () => text.commit())
  }

  const act = (name) => {
    if (!selected) { return }
    switch (name) {
      case "edit": editText(selected); return
      case "done": text.commit(); return
      case "parent": walk(parentOf); return
      case "duplicate": duplicateSelected(); return
      case "remove": removeSelected(); return
      default: if (text.active()) { text.format(name) } else { formatWhole(name) }
    }
  }

  overlay.onAction(act)

  // ── the host's own actions ─────────────────────────────────────────────────

  const offered = (el) => {
    if (!adapter.actions) { return [] }
    try { return adapter.actions(el) || [] } catch (_refused) { return [] }
  }

  const draftKey = (id, el) => `${id} ${adapter.address(el)}`

  const hostAct = (id) => {
    const el = selected
    if (!el || !adapter.act) { return }
    const action = offered(el).find((each) => each.id === id)
    if (!action) { return }
    if (!action.prompt) { send(action, el, {}); return }
    if (prompting && prompting.id === id && prompting.el === el) { overlay.prompt(null); return }
    openPrompt(action, el)
  }

  const openPrompt = (action, el) => {
    const { prompt } = action
    const key = draftKey(action.id, el)
    const choices = prompt.choices || []
    const draft = drafts.get(key) || { text: "", choice: prompt.initial || (choices[0] && choices[0].id) || null, notice: null }
    drafts.set(key, draft)
    prompting = { id: action.id, el }
    overlay.prompt({
      id: action.id,
      placeholder: prompt.placeholder,
      choices,
      choice: draft.choice,
      text: draft.text,
      notice: draft.notice,
      unavailable: prompt.unavailable,
      send: prompt.send,
      hint: prompt.hint,
      input: (value, choice) => { draft.text = value; draft.choice = choice },
      close: (value, choice) => {
        draft.text = value
        draft.choice = choice
        if (prompting && prompting.el === el && prompting.id === action.id) { prompting = null }
      },
      submit: (value, choice) => {
        draft.text = value
        draft.choice = choice
        draft.notice = null
        prompting = null
        send(action, el, { text: value, choice }, key)
      }
    })
  }

  const send = (action, el, input, key) => {
    let answer
    try { answer = adapter.act(action.id, el, input) } catch (error) { answer = { instruction: String(error && error.message ? error.message : error) } }
    Promise.resolve(answer).then((said) => {
      if (said && said.instruction) {
        const draft = key && drafts.get(key)
        if (draft) { draft.notice = said.instruction }
        if (draft && attached && selected === el && !prompting && action.prompt) { openPrompt(action, el) } else { say(said.instruction) }
        return
      }
      if (key) { drafts.delete(key) }
    }, (error) => say(String(error && error.message ? error.message : error)))
  }

  // Veils `target` (an element or an address) as pending until cleared; it
  // stays selectable.
  const setPending = (target, on, label) => {
    const address = typeof target === "string" ? target : target ? adapter.address(target) : null
    if (address == null) { return }
    if (on) { pendings.set(address, label || null) } else { pendings.delete(address) }
    schedule()
  }

  overlay.onHostAction(hostAct)

  // Files go to the host one after another, in the order given; an inserted
  // image the host names becomes the selection.
  const placeFiles = (list, target) => {
    let answer
    try { answer = adapter.files(list, target) } catch (error) { answer = { instruction: String(error && error.message ? error.message : error) } }
    Promise.resolve(answer).then((said) => {
      if (said && said.instruction) { say(said.instruction); return }
      if (said && said.made && attached) {
        const made = adapter.resolve(said.made)[0]
        if (made) { select(made) }
      }
    }, (error) => say(String(error && error.message ? error.message : error)))
  }

  const files = adapter.files ? createFiles({
    doc,
    overlay,
    address: (el) => adapter.address(el),
    editable,
    editing: () => text.active(),
    selected: () => selected,
    onFiles: placeFiles
  }) : null

  // ── listeners ──────────────────────────────────────────────────────────────

  const targetOf = (event) => {
    const path = typeof event.composedPath === "function" ? event.composedPath() : [event.target]
    const first = path.find((n) => n && n.nodeType === 1)
    return first || null
  }

  const inEditing = (node) => text.active() && node && text.element().contains(node)

  const pointerdown = (event) => {
    const target = targetOf(event)
    if (ours(target)) { return }
    if (event.button !== 0) { return }
    if (inEditing(target)) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    if (text.active()) { text.commit() }
    if (typeof view.focus === "function") { view.focus() }
    let el = target
    while (el && !editable(el)) { el = el.parentElement }
    if (!el) { return }
    hovered = el
    if (event.shiftKey) { toggle(el); return }
    const held = group.length > 0 ? members().find((m) => m === el || m.contains(el)) : null
    if (!held && (el !== selected || group.length > 0)) { select(el) }
    const grabbed = held || el
    if (grabbed === doc.body || !allowed(adapter.canMove, grabbed)) { return }
    const carried = held ? members().filter((m) => m !== doc.body && quiet(adapter.canMove, m)) : [grabbed]
    drag.arm(grabbed, event, carried, held ? () => select(el) : null)
  }

  const blocked = (event) => {
    const target = targetOf(event)
    if (ours(target) || inEditing(target)) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    let el = target
    while (el && !editable(el)) { el = el.parentElement }
    if (!el) { return }
    if (event.type === "dblclick") { editText(sentence(el)) }
    // A click no pointer made (keyboard activation, assistive technology).
    if (event.type === "click" && event.detail === 0 && el !== selected) { select(el) }
  }

  const pointermove = (event) => {
    if (drag.active() || resize.active()) { return }
    const target = targetOf(event)
    if (target === pointed) { return }
    pointed = target
    if (ours(target)) { return }
    let el = target
    while (el && !editable(el)) { el = el.parentElement }
    if (el !== hovered) {
      hovered = el
      schedule()
    }
  }

  const pointerleave = () => {
    pointed = null
    hovered = null
    schedule()
  }

  const keydown = (event) => {
    if (text.active() || ours(targetOf(event))) { return }
    const mod = event.metaKey || event.ctrlKey
    const key = event.key
    const handled = () => { event.preventDefault(); event.stopImmediatePropagation() }

    if (key === "Escape") {
      if (drag.active()) { drag.cancel(); handled(); schedule(); return }
      if (resize.active()) { resize.cancel(); handled(); return }
      if (selected) { select(null); handled() }
      return
    }
    if (mod && key.toLowerCase() === "z") { handled(); event.shiftKey ? redo() : undo(); return }
    if (mod && key.toLowerCase() === "y") { handled(); redo(); return }
    if (!selected) { return }
    if (mod && key.toLowerCase() === "d") { handled(); duplicateSelected(); return }
    if (mod || event.altKey) { return }

    switch (key) {
      case "Enter":
        handled()
        if (event.shiftKey) { walk(parentOf) } else if (textBearing(selected) || !Array.from(selected.children).some(editable)) { editText(selected) } else { walk(firstChild) }
        return
      case "Tab":
        handled()
        walk(event.shiftKey ? previousOf : nextOf)
        return
      case "Delete":
      case "Backspace":
        handled()
        removeSelected()
        return
      default:
    }
  }

  const scrolled = () => schedule()

  const listeners = [
    [view, "pointerdown", pointerdown, true],
    [view, "pointermove", pointermove, true],
    [doc.documentElement, "pointerleave", pointerleave, false],
    [view, "keydown", keydown, true],
    [view, "scroll", scrolled, true],
    [view, "resize", scrolled, false],
    ...BLOCKED.map((type) => [view, type, blocked, true])
  ]

  return {
    overlay,
    history,

    attach() {
      if (attached) { return }
      attached = true
      focusable = !doc.documentElement.hasAttribute("tabindex")
      rooted(true)
      overlay.mount()
      for (const [target, type, fn, capture] of listeners) { target.addEventListener(type, fn, capture) }
      mutated.observe(doc.documentElement, { subtree: true, childList: true, attributes: true, characterData: true })
      if (files) { files.attach() }
      schedule()
    },

    detach() {
      if (!attached) { return }
      if (text.active()) { text.discard() }
      drag.cancel()
      resize.cancel()
      attached = false
      if (files) { files.detach() }
      for (const [target, type, fn, capture] of listeners) { target.removeEventListener(type, fn, capture) }
      mutated.disconnect()
      resized.disconnect()
      rooted(false)
      if (frame !== null) { view.cancelAnimationFrame(frame); frame = null }
      if (prompting) { overlay.prompt(null) }
      overlay.unmount()
      pointed = null
      hovered = null
      selected = null
      selectedAddress = null
      group = []
    },

    attached: () => attached,
    select: (el, options) => select(el, options),
    selectAddress: (address) => select(adapter.resolve(address)[0] || null),
    selected: () => selected,
    selection: () => members(),
    clear: () => select(null),
    refresh: () => schedule(),
    undo,
    redo,
    editing: () => text.active(),
    // Applies an already recorded op to the page, with no write and no step.
    replay: (op) => ops.apply(op, host),
    perform: (op) => perform(op, { element: host.resolve(op.address) }),
    editText,
    setPending,
    pending: () => [...pendings.keys()]
  }
}
