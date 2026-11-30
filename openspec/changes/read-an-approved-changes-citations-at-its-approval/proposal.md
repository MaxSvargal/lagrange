## Why

Train23 went red because `lane/lggq-1124` moved `packages/gatehouse/lib/gatehouse/seat.ex` to `seat/prune.ex`, and an approved change that had landed after that lane forked cites `lagrange@8849aaa1e:packages/gatehouse/lib/gatehouse/seat.ex:233` (design.md, Evidence). The approved text may not be edited, so the fix was to put the file back at its old path, against the change's own task. The check judges every citation against the current tree (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:76`): a file renamed by one change breaks the text of another that nobody may correct. A draft has the opposite gap: an agent may edit it, but no tool pins its citation to the revision it read, so a later change that shortens the file leaves it red, as line 89 of `laws.ex` did (`~/lanes/t31fix-1125.md:27`).

## What Changes

- The `citations` check judges a citation of an approved or in-progress change that the current tree does not resolve against the tree of the commit that approved it (`verification/FR-1417`). A citation that resolves there is a warning that names both commits, not a failure; `verification/FR-1018` is otherwise unchanged.
- `mix gatehouse.openspec.citations --pin [CHANGE]` rewrites each citation of a draft that the current tree resolves to the form `lagrange@<sha>:path:line` of `verification/FR-1018` (`verification/FR-1418`), at the revision the tree holds it. It edits only drafts; an approved change is refused.

## Non-Goals

- Rewriting citations when a file moves: nothing is edited when a lane moves a file; the check already reads approved text at its approval.
- Archived changes: their citations are not checked (`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:42`).
- Citations in code and docs: `docs.rules` and `spec refs`.

## Metric

- Train reds on `citations` whose cited file another lane moved or shortened: 1 in 28 train logs, with 5 lanes held, and at least 1 lane-gate red. Target 0.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gate-lessons`: `verification/FR-1417` and `verification/FR-1418` added.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex`, a new task `mix gatehouse.openspec.citations`.
