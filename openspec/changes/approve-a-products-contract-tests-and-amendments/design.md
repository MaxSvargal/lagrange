## Context

`Gatehouse.OpenSpec.Approve.approve/3` decides every named change first
(`refusal/6`: status check, status, strict validation, the proposed
contract's findings, escalation) and writes only the changes that pass
(`write/3`: status, then `move_contract/3`). `move_contract/3` returns
`[]` when `proposed_contract:` is `nil`, and `File.rename!/2` overwrites
an existing `contract.yaml` without reading it. RESHER needs three more
things from the same task: its contract tests under `proposed/contract/`,
a check that an amendment keeps what was approved, and a recorded path
for a person's narrowing. This change adds them inside the same
decide-then-write shape.

## Goals / Non-Goals

**Goals:** a product with RESHER's layout approves, amends and narrows
through `mix gatehouse.openspec.approve`, and nothing reports approved
while leaving a proposed file in place.

**Non-Goals:** a new approval actor or rule table, a change to the
escalation list, a schema for product contract keys.

## Decisions

### D1. Refuse an unmoved proposed file, do not guess a move

A change with files under `proposed/` and no setting to move them is
refused (`verification/FR-1210`). Moving them by a default path would
work for RESHER but would invent a setting the product never wrote; the
refusal costs one line in `.gatehouse.exs` and its `fix:` line names it.
Reporting approved is the worse outcome: the loop then starts work on a
change with no `contract.yaml`, which `verification/FR-1142` fails only
later, at the first tick. The rule is general: after the planned moves
the proposed directory must be empty, so a stray file under a configured
`proposed/` is refused too.

### D2. The test directory's target is derived, not configured

`proposed_contract_dir: "proposed/contract"` moves to `contract/`: the
path less the directory of `proposed_contract:`, the same rule that turns
`proposed/contract.yaml` into `contract.yaml`. One setting, no second
path to keep in step. All moves are planned and refused in the decide
phase, so a refusal leaves every file in place; the writes are renames on
one file system.

### D3. The amendment rule runs whenever a `contract.yaml` exists

Not only under `--reapprove`: an `approved` change is approved again
without the flag today and its `contract.yaml` overwritten the same way.
The check is keyed on the fact that matters, an approved contract on
disk. Scenario entries are compared by `id`, `test` and `app` in the
package, not by the comparator: they are the contract's core shape and
every product shares it.

### D4. The comparator is a behaviour with a line-order default

`Gatehouse.OpenSpec.ContractComparator` has two callbacks,
`section(key, approved, proposed)` and `test_file(path, approved,
proposed)`, each returning `:additive` or `{:narrower, reason}`. The
default `Lines` judges by structure (lists keep elements, mappings keep
keys, `version:` does not shrink) and by line order for files. A line
order rule refuses a test file that `mix format` reflowed; a product
whose tests are ExUnit can name a module that compares `test` blocks by
AST, which the package cannot know (a package names no product). The
setting holds a module, read in `Gatehouse.OpenSpec`'s settings like the
other keys.

### D5. Status scope: widening for any listed status, narrowing by a person

`reapprove_statuses:` (default `["in-progress"]`) lists the statuses
`--reapprove` accepts; `approved` and `draft` are accepted as today.
RESHER sets `["in-progress", "implemented"]`, because its changes are
amended after implementation when a review adds a scenario. A widening
amendment of an `implemented` change only adds obligations, and the
approval's other rules still apply, so the orchestrator may make it
under the escalation list. A narrowing of any status is a person's
(`verification/FR-1213`). Lagrange keeps the default, so `verified` and
`archived` stay refused with `approve.not_draft`.

### D6. A narrowing is named by an SCR's `Covers:` lines

`Gatehouse.OpenSpec.Scr` already reads acceptance and `Covers:` anchors
(`verification/FR-1135`). A narrowing reuses both, with three anchor
forms: `contract.yaml#<scenario id>`, `contract.yaml#<key>` and
`contract/<path>`. Every element the comparison finds narrowed must be
covered by an accepted SCR of the same change; an uncovered one is named.
`--narrow` takes one change so that the SCR, the commit and its trailer
describe one decision.

### D7. Trailers name the kind and the change

A commit that approves a change holding a `contract.yaml` carries
`Approval-Kind: amendment` (or `narrowing`) and one `Amends: <change>`
per such change, after the existing `Approved-By:`, `Approval-Rule:` and
`Person:` trailers. A first approval adds no trailer, so existing
readers of approval commits are unchanged.

### D8. What stays

The new refusals sit after strict validation and the proposed contract's
findings and before escalation, in `refusal/6`, so `--check`, the
friction ledger (each new key gets a row in
`packages/gatehouse/priv/refusal_fixes.tsv`), the `fix:` lines and the
readiness report of `verification/FR-1178` cover them unchanged. Where
`verification/FR-1188` (guards) lands, its print and its orchestrator
refusal run before these checks and are not touched.

## Risks / Trade-offs

- The line-order default may refuse an amendment a person sees as
  additive (a reflowed file). The fix is a product comparator or a
  person's `--narrow` with an SCR; neither weakens the rule.
- Changes in Lagrange's tree that are `approved` with a proposed contract
  waiting and a `contract.yaml` will meet the amendment check on their
  next approval. That is the check doing its work.
- `openspec/specs/verification/spec.md` grows by about 7,000 bytes to
  about 159,000 against the 160,000 cap. The archive may need a split of
  the spec first.
