## Why

Owner, 2026-12-07 (translated): "Yes, take them all. Some already have
specs; update them and take them into work." This is one of the
orchestrator's 11 proposals to speed up precommit and automate and improve
the platform.

A Lagrange commit took a public module away from a product that still
called it, and the product's pin bump failed to compile (`## Evidence`). Lagrange
e4941c1f34 removed `LagrangeWeb.Shell.Live.Activity` from the web kit
("Axonn holds its own"). Axonn `main` still aliased it at
`axonn@main:apps/axonn_web/lib/axonn_web/live/studio/sync.ex:14`, so the 2026-12-07
pin bump broke at compile, found by an agent who did not make the removal.
The same break had already hit Axonn and Reelsberry on 2026-12-04.

`refuse-removing-a-module-a-product-still-names` (approved) refuses the
push that drops such a module while a canary product names it
(`ops/lib/canary.ex:313`). It stops
there: the refusal tells the lane author to "drop the dependency in the
product first", and nobody opens that work. It reads the sources of the
canary checkout, not the product's `main` as the estate records it. It
leaves out a rename, and a removal that reaches `main` through the land
queue instead of a push. It offers no way to accept the break, so a
removal a person wants anyway waits with no recorded decision.

## What Changes

- **A removal or rename of a public or extension module opens the
  product's work (`gates/FR-1588`).** When a commit takes a module away or
  gives it another name, where the module is a `module` row of a package's
  `api.snapshot` (the public and extension tiers of
  `state-the-public-surface`), the check reads each listed product's
  `main`, at the ref the estate's repo row records, with the module set of
  `refuse-removing-a-module-a-product-still-names` (its design D1, D2). For
  each product that still names the module it opens one inbox item keyed
  `removal:<module>:<product>` in that product's loop, naming the file and
  line, the module, the commit and the replacement when a rename gives one.
  A product that cannot be read is printed as unchecked and opens nothing.
- **The landing waits for the product's commit or the person's waiver
  (`gates/FR-1589`).** The check holds the removing commit's branch in the
  land queue (`Gatehouse.OpenSpec.Land.hold/3`) while any
  `removal:<module>:<product>` item is open. The hold lifts when the check
  reads the product's `main` and no longer finds the name, or when the
  person waives the item (`mix lagrange.loop waive removal:<module>:<product>
  --reason TEXT`), which records the reason in the change and closes the
  item. A waived item is never opened again for the same commit.

## Non-Goals

- The push refusal itself: `gates/FR-1583` keeps it. This change adds what
  follows a refusal: the item, the hold and the waiver. Whether the two
  become one gate is Open Question 1.
- Raising the product's pin: `raise-a-consumers-pin-after-a-green-platform-main`
  does it once Lagrange `main` is proved. This change only keeps a removal
  off `main` while a listed product's `main` still names the module.
- Removed functions of a kept module (`platform/FR-061`), and a module a
  product defines under the same name.
- Writing the product's fix. The item names the work; the product's loop
  takes it as any other.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: `gates/FR-1588`, `gates/FR-1589`.

## Open changes matched

- `refuse-removing-a-module-a-product-still-names` (approved, not edited):
  the removed-module set and the source read this change reuses; the gap is
  the item, the hold, the waiver, renames and the estate's product ref.
- `list-a-products-domain-crossings-at-its-pin-bump` (draft): considered
  and not extended. It writes exemption rows for domain boundaries at an
  upgrade; it has no removed-module case.
- `raise-a-consumers-pin-after-a-green-platform-main` (approved, not
  edited): cited for the raise that follows a landed removal.
- `publish-the-internals-products-still-name` and
  `name-public-replacements-for-the-internals-products-use` (approved):
  supply the replacement a removal names; no overlap.
- `upgrade-a-product-that-does-not-compile-yet` (approved): a module its
  declared renames cover is not held.

## Impact

- `ops/lib/canary.ex` (lagrange_ops): the removed-or-renamed set is shared with
  `refuse-removing-a-module-a-product-still-names`; the product's `main`
  read beside it.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex`: the hold
  and its lift through the existing `hold/3` and `unhold/2`.
- `packages/lagrange_loop`: the item (`Lagrange.Loop.Inbox.open/2`) and a
  `waive` command.

## Consumers

- Lagrange's own prepush canary step (`ops/lib/canary.ex`): it opens the
  item and holds the landing for a removal or rename.
  Cost: a removal waits for a product commit, or a waiver, before it lands.
  Escape hatch: `mix lagrange.loop waive` with a reason.
- Axonn and Reelsberry: a removal that names a module in their `main`
  reaches them as one item before it lands, not as a compile failure at the
  next pin bump.
  Cost: one item to answer per removed module.
  Escape hatch: the same waiver, or a product module of the same name.

## Metric

`pin_raises_broken_by_a_removed_module` (as in
`refuse-removing-a-module-a-product-still-names`): two on 2026-12-04, one
on 2026-12-07 (Axonn to the pin after e4941c1f34); target 0.

## Evidence

Dated 2026-12-07, Lagrange `server/main` 92362cdaa6.

| What | Where |
|---|---|
| `Live.Activity` removed, "Axonn holds its own" | Lagrange e4941c1f34 (2026-12-03) |
| Axonn `main` still names it | `axonn@main:apps/axonn_web/lib/axonn_web/live/studio/sync.ex:14` |
| The 2026-12-07 pin bump failed to compile | Axonn pin raise, orchestrator's report |
| The push refusal reads canary sources and stops there | `ops/lib/canary.ex:313` to `:385` (`removed/2`, `refusal/2`) |
| A hold and its lift exist | `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:310` to `:314` |
| An item opens by key | `packages/lagrange_loop/lib/lagrange/loop/inbox.ex` (`open/2`) |

## Open Questions

1. Does `gates/FR-1583`'s push refusal give way to the hold of
   `gates/FR-1589` (one gate, the product item as its fix line), or do both
   stay? Draft assumes both stay until the owner decides.
2. Where does the item open for a product whose loop runs on another host:
   the product's own inbox, or the orchestrator's with the product named?
