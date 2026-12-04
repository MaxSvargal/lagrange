## Why

Two dev-machine failures cost a run each and named the wrong cause. A prepush ran for minutes inside the shared heavy-run queue (`testing/FR-935`) and then failed `ops/test/platform/backups_container_test.exs` with its own disk precondition, because the Docker VM had 807 MB free; nothing checked the disk before the first step. Separately, `.sobelow-skips` rows are fingerprinted by sobelow's `Finding.fingerprint/1` over `[type, vuln_source, filename, vuln_line_no]`, so inserting a line above a reviewed `binary_to_term` call turns it back into a finding, and the fix is to re-mark a line number nobody reviewed.

A third gap is in the lock itself. `testing/FR-935` makes `mix prepush` (`gates.ex:383`), the test lanes (`lanes.ex:153`) and a Molecule scenario (`molecule.ex:237`) take one machine lock. A fixture rehearsal through `mix host.rehearse` runs `release.sh build`, which builds the product's release and the gateway's (`rehearse.ex:47`, `release.sh:244`), and takes no turn.

A fourth gap is shared state. Worktrees under `lagrange-wt` link one `deps` (`lagrange-wt/main/deps` is a symlink to `lagrange/deps`). On 2026-11-05 it was stale against a lane's lock on ecto, ash_sql, ash_authentication, ex_sandbox and ash_sandbox, so an agent copied it and compiled cold. A `mix deps.get` in one worktree rewrites every other worktree's dependencies. `docs/agents/testing-runs.md:80-85` already says a worktree needs its own `_build`, cloned and not linked, and says nothing of `deps`.

## What Changes

- **A heavy run refuses a full Docker disk up front.** Once it holds the machine's turn, a heavy run that uses Docker reads the Docker VM's free disk and refuses below a floor (3 GB, configurable), naming the free space, the floor and the cleanup command, before any step starts.
- **A host rehearsal takes the machine's turn.** `mix host.rehearse` holds the heavy-run lock for a fixture rehearsal, as a Molecule scenario already does, and a second heavy run waits and prints its label, pid and directory.
- **A checkout owns its deps.** `mix precommit` fails first when `deps` links outside the checkout or a dependency differs from the lock (`testing/FR-1024`). `mix gatehouse.worktree add PATH BRANCH` creates a worktree with copy-on-write clones of `deps` and `_build`, then runs `mix deps.get` against the branch's lock.
- **A Sobelow skip names the code it skips.** `mix sobelow` through Gatehouse reads skips from a table keyed by check, file and the flagged line's text, each with a reason. Moving the code keeps the skip; editing the flagged line ends it. The 13 rows in `packages/*/.sobelow-skips` move to the table, and a non-empty `.sobelow-skips` fails the step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the heavy run's disk precondition, the host rehearsal's turn, how a Sobelow finding is skipped, and a checkout's own deps (`testing/FR-1024`).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run.ex`: the disk probe after the lock is held.
- `packages/lagrange_host/lib/mix/tasks/host.rehearse.ex`: the fixture path takes `Gatehouse.HeavyRun.turn/2` when Gatehouse is loaded.
- `packages/gatehouse/lib/gatehouse/sobelow.ex`: reads sobelow's JSON findings and filters them against the skip table.
- `packages/*/.sobelow-skips`: replaced by `.sobelow-skips.tsv` per project.
- `.gatehouse.exs`: `heavy_run: [docker_free_floor: ...]`.
- `packages/gatehouse`: a `deps_own` step first in precommit, and `mix gatehouse.worktree`. `docs/agents/testing-runs.md` names it in place of the hand `cp -Rc`.
- Axonn: `apps/axonn/.sobelow-skips` (2 rows) and `SOBELOW-SKIPS.md` move to the table on its next pin bump.

## Non-Goals

- A memory floor, or reading exit 137 as out of memory. A later task, once the disk floor proves the shape.
- Pruning Docker from a gate. The refusal names the command; a person or agent runs it.
- Changing which Sobelow checks run or their threshold.

## Assumptions

- The Docker VM's free space is what `df` reports for `/` inside a container from an image the run already has, which on Docker Desktop is the VM's data disk.
- A heavy run "uses Docker" when the gate's step list includes a step tagged `docker:` or the label is a Molecule scenario or image build; a run without Docker skips the probe.
- Keying a skip by the flagged line's trimmed text is narrow enough; two identical flagged lines in one file share one row.

## Consumers

- Axonn: runs `mix prepush` and Molecule scenarios through `Gatehouse.HeavyRun` on the same machine, and keeps its own `.sobelow-skips`.
- Reelsberry: takes both through its pin; it has no skips today.

Cost: one probe call per heavy run; one table format and a JSON read in `Gatehouse.Sobelow`.
Escape hatch: `docker_free_floor: 0` in `.gatehouse.exs` turns the floor off; a skip row with a reason for any finding a team accepts.
