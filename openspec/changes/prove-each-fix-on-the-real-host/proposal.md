## Why

The owner asked on 2026-11-29 why the warm build of loop slots is being fixed for the fifth time while nothing works (translated). The lane lgtestreview-1129 traced every attempt (design.md, `## Evidence`). Each one closed green, and none was proved by its effect on the loops host after it landed:

- `start-loop-worktrees-from-a-warm-build` (`coding-loop/FR-446` to `FR-451`) ticked its measurement task 7.1 with the thresholds missed: slot prepare median 67.1 s against 60 s, 90th percentile 249.8 s against 180 s, hit rate 49.8 % against 90 % (`openspec/changes/start-loop-worktrees-from-a-warm-build/tasks.md`, task 7.1). It is still `approved`, all tasks ticked, and nothing reads the thresholds again.
- `seed-each-packages-dependency-build-into-a-slot` (`coding-loop/FR-1600`) landed its code through the hotfix merge `00091ef34` ("onto main without the gate"). Its own lane wrote that it was proved only by stand-in tests and that the first real seed after landing would be the proof. On 2026-11-29 the two newest RESHER seeds held 0 of the 25 Lagrange package apps, and RESHER slots 2, 3 and 5 compiled 7 of them each between 08:47 and 08:58Z.
- 346 of the 726 open changes have a `## Metric` section. No code reads one: the only `## Metric` in `packages/gatehouse_openspec/lib` is the template at `packages/gatehouse_openspec/lib/gatehouse/open_spec/gen/change.ex:86`. A metric there has no owner, no probe and no alarm.

A green test proves that the code does what its author modelled. It does not prove that the model matches the host. Only a check on the host can show that, and today no rule requires one.

## What Changes

- **A change with a metric names a probe and an owner (`verification/FR-1601`).** A draft created on or after this change lands, whose proposal has `## Metric`, SHALL hold in that section a `Probe:` line (a read-only command and the host it runs on, exit 0 when the outcome holds) and an `Owner:` line (a role). Its tasks SHALL end with a probe task. That task is ticked only with a `Probe-result:` note: date, host, exit 0 and the first output line, dated after the newest commit of the change. `mix openspec.check` reports a draft that lacks them. `mix gatehouse.openspec.archive_ready` refuses a change whose probe task is unticked.
- **The host keeps running the probe (`coding-loop/FR-1904`).** Once a day, the health pass runs the probe of each change whose probe task was ticked in the last 30 days, archived or not, read-only, bounded to 60 s. A nonzero exit or a timeout is a `probe:CHANGE` alert for the orchestrator naming the owner, the command, the exit and its first lines. The alert is resolved when the probe passes again.
- The first probe is `slot-builds`: for the 3 newest seeded slots of a repository, it counts the dependency and package apps under `_build/test/lib` that were built after the slot's seed copy. It passes at 0. The lane that fixes the warm seed (lgslotwarm-1129) can name it in its change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-1601` (added).
- `coding-loop`: `coding-loop/FR-1904` (added). It adds one check to the health pass of `coding-loop/FR-1616`.

## Non-Goals

- Rewriting the 346 approved changes that have a metric: approved text is not edited. The rule applies to drafts created after it lands. An approved change can get a probe through an SCR when its owner wants one.
- Fixing the warm seed: that belongs to lgslotwarm-1129.
- A metrics store or dashboard. The probe is a command and its exit code.

## Metric

- Changes closed with their metric missed or unmeasured on the host: at least 2 in the warm build chain alone (evidence 1 and 2). Target 0 for changes created after this one lands.
- Probe: `bash packages/lagrange_loop/priv/probes/probe-coverage.sh openspec/changes` on the loops host, exit 0 when every draft created after this change landed and holding `## Metric` has `Probe:` and `Owner:`.
- Owner: orchestrator.

## Impact

- `packages/gatehouse_openspec`: the proposal check and `Gatehouse.OpenSpec.ArchiveReady` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:24`), and the tick check of `Gatehouse.OpenSpec.TaskLedger` for the `Probe-result:` note.
- `packages/lagrange_loop`: one check in `Lagrange.Loop.HealthPass.findings/1` (`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:139`) and the probe scripts under `packages/lagrange_loop/priv/probes/`.
- The change template in `packages/gatehouse_openspec/lib/gatehouse/open_spec/gen/change.ex:86` gains the two lines.
