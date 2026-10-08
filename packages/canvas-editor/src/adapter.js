// The adapter contract: everything the editor needs that depends on where it
// runs. Typedefs only.

/**
 * @typedef {{text: string, format?: string, href?: string} | {locked: string, label: string} | {br: true}} Segment
 *
 * @typedef {object} Answer
 * @property {boolean} [ok]
 * @property {string} [instruction]  the write could not be made; shown, and the preview kept
 * @property {number|string} [head]  what the next reversal of this step names
 * @property {string} [made]         the address a duplicate's copy now has
 *
 * @typedef {object} Action  a toolbar action the host supplies
 * @property {string} id
 * @property {string} label
 * @property {string} [icon]
 * @property {{placeholder?: string, choices?: {id: string, label: string}[], initial?: string, unavailable?: string}} [prompt]
 *   a dropdown asking for text and one choice; `unavailable` says why it cannot be used instead
 *
 * @typedef {object} Adapter
 * @property {(el: Element) => string|null} address
 * @property {(address: string) => Element[]} resolve
 * @property {(el: Element) => true|{instruction: string}} [canMove]
 * @property {(el: Element) => true|{instruction: string}} [canRemove]
 * @property {(el: Element) => true|{instruction: string}} [canEditText]
 * @property {(el: Element) => string} [label]
 * @property {(el: Element) => Segment[]} [segments]
 * @property {(copy: Element, made: string|null) => void} [copied]  readdress a duplicate's copy
 * @property {(el: Element) => number} [count]  how many elements a write to `el` changes
 * @property {(op: object, context: object) => Promise<Answer>|Answer} commit
 * @property {(entry: object) => Promise<Answer>|Answer} revert
 * @property {(entry: object) => Promise<Answer>|Answer} [reapply]
 * @property {(el: Element|null, members: Element[]) => void} [selected]  `members` holds every selected element, `el` last
 * @property {(el: Element) => Action[]} [actions]  the host's actions for the selected element
 * @property {(id: string, el: Element, input: {text?: string, choice?: string}) => Promise<Answer|void>|Answer|void} [act]
 *   an `instruction` answer reopens the dropdown with the text kept and says it
 * @property {(files: File[], target: {replace: Element} | {insert: {parent: Element, index: number}}) => Promise<Answer>|Answer} [files]
 *   image files dropped or pasted; `made` names an inserted image, which becomes the selection
 */

export {}
