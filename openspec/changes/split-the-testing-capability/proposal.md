## Why

`openspec/specs/testing/spec.md` holds 160060 bytes, over its 160000 row
in `openspec/specs/bytes.ceiling` (measured on `main` 2026-11-05). Open
changes add 63 more `testing` requirements. The capability
holds two subjects: how a test is written and run, and how the gates,
ratchets and hooks around the code behave. Gate requirements now make up
much of what is added. The owner decided on 2026-11-05 to split the
capability and not to raise the row.

## What Changes

- **A new capability, `gates`**, receives 26 living requirements whose
  subject is a gate step, a ratchet or ceiling row, a hook, or the
  machinery that runs them (design D2). Each keeps its id
  (`testing/FR-NNN`), its text and its scenarios verbatim. The id is a
  namespace, not a directory: `openspec/specs/hosting-routing/` already
  holds `routing/FR-*` and `hosting/` holds `sandbox/FR-*`.
- **`testing` loses the same 26** through REMOVED deltas that name the
  move. It falls from 160060 to 130440 bytes, and `gates` starts
  near 30000. Both are well under the 160000 row.
- **No citation changes.** Every `# protects:` line, scenario tag,
  `obligations.lock` row and `unlinked_scenarios.baseline` row names the
  id, which is unchanged. The lock digests the normative text, which is
  moved byte for byte.
- **Open changes that add a gate requirement to `testing` retarget it to
  `gates`** before they archive (design D3), so `testing` stops growing
  with gate rules. A new gate requirement after this change takes a
  `gates/FR-NNN` id.
- **A script makes the move repeatable**: it regenerates both deltas
  from the living spec and checks that they match. A requirement that
  another change modifies before this one archives is therefore moved in
  its new form.

## Non-Goals

- Renumbering: a mapping table for 26 ids would touch every citation
  for no reader's benefit.
- Changing any requirement's text. A wording fix found on the way is a
  change of its own.
- Moving `testing/FR-305`: `declare-the-public-surface-in-one-place`
  removes and re-adds it, and a second ADDED claim on it would collide.
  It moves once that change archives (task 3.2).

## Capabilities

### New Capabilities

- `gates`: the gate steps, ratchet and ceiling rows, hooks and the
  machinery that runs them.

### Modified Capabilities

- `testing`: 26 requirements leave for `gates` with their ids.

## Impact

- `openspec/specs/testing/spec.md` and a new `openspec/specs/gates/spec.md`
  (at archive), and `openspec/specs/bytes.ceiling` (a `gates` row and a
  lower `testing` row, at archive).
- The `specs/testing/spec.md` deltas of the open changes that design D3
  lists, each split into `specs/testing/` and `specs/gates/`.
- `ops/scripts/move_requirements.exs`, the move script, in the app
  lagrange_ops.
- Tests are not edited. The moved scenarios this change's contract
  grades are held by the suites of the apps gatehouse,
  gatehouse_openspec, lagrange_ops and lagrange_test_kit, where they are
  tagged today.

## Consumers

- Axonn, Reelsberry, RESHER: cite ids, not capability paths, so nothing
  changes. Cost: none.
- A spec lane drafting a gate rule: allocates with
  `mix gatehouse.openspec.id_next gates` and writes under
  `specs/gates/`. Cost: one word.
