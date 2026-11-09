# SCR-002: the kit's toggles click through inline handlers the default policy refuses

Recommended: add task 1.4: the kit's `toggle/1` and `toggle_group_item/1` stop using an inline `onclick`, so the default stays free of `'unsafe-hashes'`.

Status: proposed

## Trigger

Signature: contradiction
Criterion: web-shell/FR-434 (default policy) against tasks.md 3.1 (no violation with the product's entries)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> The default policy SHALL load scripts only from the endpoint's own and
> static origins and by the hash of each inline script the shell's root
> layout renders; its `script-src` SHALL hold neither `'unsafe-inline'`
> nor `'unsafe-eval'`.

## Why the loop cannot satisfy it

Task 3.1's Axonn browser run against the pin with this change logged 10
`script-src-attr` refusals on `/workspace/studio`, every one from the
web kit itself, not from Axonn:

- `packages/lagrange_web_kit/lib/lagrange_web/shell/ui/toggle.ex:60`,
  `onclick="const i = this.querySelector('.toggle-input'); i.checked = !i.checked"`
- `packages/lagrange_web_kit/lib/lagrange_web/shell/ui/toggle_group.ex:100`
  and `:135`, `onclick="this.querySelector('.toggle-input').click()"`

An inline event handler runs under CSP only with `'unsafe-hashes'` and
the handler's hash in `script-src`. The default holds neither, so on
every shell page a kit toggle no longer toggles. The product can clear
it through `csp:` (Axonn's draft adds `'unsafe-hashes'` and both
handler hashes), but then every product that renders a kit toggle has
to carry the kit's own hashes, and they break silently whenever the
kit edits a handler's text. Nothing in tasks 1.1 to 1.3 touches these
components, and design D3 counts only the root layout's two scripts.

## Fault layer

Plan

Design D3 lists the inline scripts the shell renders and misses the
inline handlers its components render. The requirement is sound; the
plan has no task for the kit's own code that the requirement refuses.

## Proposed replacement

> 1.4 Move `toggle/1` and `toggle_group_item/1` off inline `onclick`
> (a `phx-click` `JS` command or a delegated listener in the kit's
> client script), keeping the comment's guard that one press runs the
> button's own `phx-click` once. Verify with a `toggle` rendered under
> the default policy in the kit's browser tier: one press flips the
> input once and the page logs no `script-src-attr` refusal; oracle:
> the inline `onclick` restored fails it.

## Behavior change?

**YES**

The kit's toggle markup changes (no `onclick` attribute), and a product
that styles or tests against that attribute sees the difference. The
alternative below changes the default policy instead. Either way a
person decides.

## Blast radius

coupled
Capabilities affected: web-shell, the kit's UI components

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/web-shell/spec.md
- [x] tasks.md (a new 1.4, by the owner)
- [ ] tests for web-shell/FR-434

## Alternatives considered

- Add `'unsafe-hashes'` and both handler hashes to the default.
  Rejected as the recommendation: it lets any inline handler with that
  exact text run on every page, and the hashes drift with the
  component's text; a test would have to pin them. It is the smallest
  change if the owner prefers it, and needs no product entry.
- Leave it to products through `csp:`. Rejected: every product carries
  the kit's internals, and Axonn's draft does so today only as a stopgap
  marked to be removed when this SCR is resolved.
