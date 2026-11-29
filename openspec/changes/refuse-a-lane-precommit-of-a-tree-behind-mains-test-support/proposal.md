## Why

On 2026-11-27 at 20:33Z six RESHER lane precommits ran on the check host 178 at once, each on a tree cut before main's
socket-buffer fix (RESHER lane rsmem2, `config/test.exs` and a test helper). Each held several GB: memory PSI full avg60 was 91%,
swap 7 of 7 GB, load 351, system CPU 88%, the Postgres container 19.8 GB, and the seats were cut from 8 to 5. The fix was already
on main; the lanes had not merged it.

`lagrange-lane-gate` reads the bundle, probes its tree and takes a seat (`lagrange@493844003:packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:789-796`)
and never compares the tree with the mirror's main. `deployment/FR-1586` (approved) refuses a run by free memory and the expected peak of
the last five runs of the repository and gate; it cannot see that these six trees would each cost three times that peak, because the
peak it reads belongs to trees that had the fix. `merge-main-into-a-lane-branch-past-its-age-limit` (`coding-loop/FR-956`, approved)
merges main by branch age at push time, not by what main fixed in the test support.

## Evidence

- 2026-11-27 20:33Z, 178: six RESHER precommits of trees without the rsmem2 fix, figures above (lane brief of gapdrafts2-1127).
- `lagrange@493844003:openspec/changes/record-each-gate-runs-memory-peak-and-cpu-seconds/proposal.md:23-26`: one RESHER precommit read 20.6 GB, others 1.2 to 4.6 GB on the same day.
- `lagrange@493844003:openspec/changes/admit-a-gate-run-by-cpu-pressure-and-free-memory/specs/deployment/spec.md:3`: the admission bound by expected peak, which counts per-run peaks and so already covers the memory half of the ask once runs are recorded.

## What Changes

- **`deployment/FR-1607`: a row names the files that make a tree gate-relevant.** A repository row of the inventory MAY carry `gate_relevant: [GLOB, ...]`
  (for example `test/support/**`, `test/test_helper.exs`, `config/test.exs`, `mix.lock`). The entry exports it as `LANE_GATE_RELEVANT`.
- **`deployment/FR-1608`: a precommit of a tree missing a main commit that touched those files is refused.** After the entry probes the bundle's tree and before it takes a seat, it lists the commits of the mirror's main, since the merge base with the bundled commit, that changed a gate-relevant file. When there is one, it exits 2 with a line naming each (short sha and subject, at most ten) and the command that merges main. A row with `behind: merge` instead runs the gate on a scratch merge of main into the bundled commit and prints that the verdict belongs to the merged tree, not the lane's.

## Non-Goals

- Memory admission by peak: `deployment/FR-1586` and `testing/FR-1586` (recorded peaks) exist; this change adds no admission rule.
- Prepush and `step:*` runs, which take main's own tree.
- Judging whether a main commit is a fix: any commit on a listed file counts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1607`, `deployment/FR-1608` (added); they extend `deployment/FR-496` (row keys read by the entry).

## Metric

- Precommit runs of a tree missing a gate-relevant main commit that reach a seat: 6 on 2026-11-27 evening. Target 0 for a row with `gate_relevant`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/` (the lane-gate script, `lane-gate.env.j2`, defaults, usage text), the row schema, `packages/lagrange_host/test`.
