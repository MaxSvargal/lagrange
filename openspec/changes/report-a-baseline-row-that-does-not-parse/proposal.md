## Why

A baseline row that does not parse is dropped without a word, and a memory check whose step has no row passes. On 2026-11-28 the hotfix `b95fb3eac` raised the `registries` row of `ops/baselines/memory.tsv` from 22 to 56 MB and appended a free comment (`; 2026-11-28 measured 56 MB on check host 178 ...`) after the `# change:` note. The annotation pattern accepts only `change|owner|until|forced` notes (`lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/bookkeeping.ex:10`), so the line did not match it and the whole tail stayed in the row body; `key_values/2` took the first word as the key and everything else as values (`lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/bookkeeping.ex:236-238`). `Memory.read/1` keeps only a row whose values are exactly one integer (`lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/memory.ex:21`), so it dropped the row silently; `Memory.over/2` then skips a step whose `accepted[name]` is nil (`lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/memory.ex:99-100`), so the registries memory check had no row and passed any peak. The same commit sent `dead_paths` red on a stale row (`lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/dead_paths.ex:75-85`). It was fixed by hand in `fc93b5d25`, which cut the comment. Nothing in the gate said "this row is malformed"; a person found it by reading a red they did not expect.

Open drafts and approved changes checked first (grep over `openspec/changes/*/proposal.md` for `baseline`, `malformed`, `does not parse`, `memory row`, `baseline row`, `no row`): `give-every-ratchet-an-owner-and-an-end` (approved) governs the owner and end notes of a row, not a row that fails to parse; `rerun-a-loop-gate-red-that-belongs-to-the-base-or-the-database` (draft) reruns a base red, it does not report a malformed row; `derive-a-products-tests-from-its-declarations` matched only on "no row" in another sense. No change fits, so this is a new draft.

## Evidence

- Code, key taken from the row: `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/bookkeeping.ex:210-223` (`row/2`), `:236-238` (`key_values/2`), `:341-345` (`numbered/2`, which numbers rows but does not validate them).
- Code, row dropped: `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/memory.ex:20-25` (`read/1`, the pattern `values: [mb]` and `{mb, ""} <- [Integer.parse(mb)]` discard a bad row).
- Code, step without a row skipped: `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/memory.ex:93-102` (`over/2`, the filter `base = accepted[name]`), reached from `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/gates.ex:600-615` (`held/2`).
- Code, the only row check: `lagrange@8a540ed16:packages/gatehouse/lib/gatehouse/dead_paths.ex:75-85` (`stale_memory/2`, names a row with no gate step, never a step with no row or a row that does not parse).
- History: `git show b95fb3eac -- ops/baselines/memory.tsv` (the comment added), `git show fc93b5d25 -- ops/baselines/memory.tsv` (the comment cut).

## What Changes

- **`verification/FR-1594`: a baseline row that does not parse is reported with its file and line.** A row of a `memory:` baseline whose values are not exactly one non-negative integer after its key is a finding `malformed_row` with `file:line`, the key and the text it could not read, raised by the same check that reports a stale row. `Memory.read/1` keeps its map but the finding names every row it dropped.
- **`verification/FR-1595`: a memory check names a step that has no row.** When the memory hold runs over the results of a gate, each measured step with no baseline row is named in the gate summary as `<step> has no memory row` (the step is not held, as today), so a missing row is visible in the run that missed it.

## Non-Goals

- Parsing free comments after a `# change:` note (the row stays strict).
- Adding rows for unmeasured steps, or changing the bound of `verification/FR-905`.
- The `.ceiling` and other baseline kinds beyond the `memory:` baseline.

## Capabilities

### Modified Capabilities

- `verification`: adds `verification/FR-1594` and `verification/FR-1595`, beside `verification/FR-905`.

## Consumers

- `packages/gatehouse/lib/gatehouse/memory.ex` and `packages/gatehouse/lib/gatehouse/dead_paths.ex`: every gate run that reads `ops/baselines/memory.tsv`.
  Cost: one pass over a ten-row file per run.
  Escape hatch: none needed; a well-formed file reports nothing.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Malformed memory rows the gate names (2026-11-28, `b95fb3eac`) | 0 of 1 | 1 of 1, with file:line |
| Measured steps with no row named in the summary | 0 | all |

## Impact

- `packages/gatehouse/lib/gatehouse/memory.ex`, `packages/gatehouse/lib/gatehouse/dead_paths.ex`, `packages/gatehouse/lib/gatehouse/gates.ex`.
