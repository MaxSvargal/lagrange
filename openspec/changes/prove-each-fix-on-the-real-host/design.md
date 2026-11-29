## Context

The loop closes a change when its tasks are ticked and its gates are green. Gates run tests on the CI server 178 against fixtures; nothing after landing looks at the loops host. A `## Metric` section exists in half the open changes, as a sentence. The lane lgtestreview-1129 (report `~/orch/lgtestreview-1129.md` on 130) traced the warm build of loop slots, fixed by at least seven changes and two hotfixes since 2026-11-15, and found that every closure rested on tests or on a measurement that was recorded and then ignored.

## Evidence

1. `openspec/changes/start-loop-worktrees-from-a-warm-build/tasks.md` task 7.1, ticked: "Lagrange misses three thresholds: slot wall median 67.1 s, 90th percentile 249.8 s, hit rate 49.8 %; `_loop/warm` holds 6 keys over the bound 4". The change is `approved` with 10 of 10 tasks ticked.
2. `openspec/changes/seed-each-packages-dependency-build-into-a-slot/tasks.md`: 0 of 4 tasks ticked on main, while the code is on main (`1479969e3`, `eb147e6d3`) through `00091ef34` "Hotfix lgslotbuild-1128: merge lane/lgslotbuild-1128 onto main without the gate". The lane report (dev1 `~/lanes/lgslotbuild-1128.md`) says the change was proved only by stand-in tests and that the first real seed after landing would be the proof; that figure was never taken.
3. The loops host 130, read on 2026-11-29 as dev1, read-only:
   - `_loop/warm/f09ffad529.../COMPLETE` (sealed 06:14Z) and `5a9cc22738.../COMPLETE` (01:37Z), the two RESHER seeds built after `coding-loop/FR-1600` landed: `deps/lagrange/packages/` lists 25 Lagrange packages, and none of them is under the seed's `_build/test/lib`. The only package build either seed holds is RESHER's own `packages/dated_records`.
   - `_loop/slots/resher-95382337/{2,3,5}/_build/test/lib`: `jason/ebin` carries the seed copy time 08:47Z, while `gatehouse`, `gatehouse_openspec`, `lagrange_kernel` and 4 more Lagrange package apps were built in the slot between 08:50 and 08:58Z, 7 per slot. Slot 4: 8 of 8 built in the slot.
   - Lagrange: the newest sealed Lagrange seed is `191ea7416b...`, sealed 2026-11-19 and last used 2026-11-20. `mix.lock` moved on 2026-11-20, 11-21, 11-24 (twice) and 11-25, so no Lagrange slot has started warm since 11-20. The key `5be9b1364d...` has had no `COMPLETE` since 03:13Z, and four lock files `*.lock.stale-*` (03:13, 03:46, 04:37, 05:39Z) show four writers that ended before sealing it.
   - `_loop/warm` holds 8 sealed keys; `coding-loop/FR-446` keeps 3 plus the live ones.
4. `git log` of `/srv/git/lagrange.git` since 2026-11-15: 7 merges whose subject says "without the gate"; the newest two (`00091ef34`, `8878b5c55`) carry warm or slot code.
5. `grep '^## Metric' openspec/changes/*/proposal.md`: 346 of 726 changes. `git grep '## Metric' packages/gatehouse_openspec/lib`: only the template line `packages/gatehouse_openspec/lib/gatehouse/open_spec/gen/change.ex:86`.

## Goals / Non-Goals

Goals: a fix is done when the host shows its effect, not when its tests pass, and a later regression of that effect alerts someone named. Non-goals: the proposal's.

## Decisions

- **D1. The probe is a command and an exit code.** No metrics store: a probe is a read-only shell or `mix` command with a 60 s bound, exit 0 when the outcome holds, printing its figure on the first line. That is the smallest thing an agent, a person and the health pass can all run the same way.
- **D2. The change stays open until the probe passes.** The last task of a change with a metric is the probe task. Its tick needs a `Probe-result:` note dated after the change's newest commit, so a probe run before landing does not count. `archive_ready` refuses while it is unticked. A probe that fails gets a new task in the same change, not a new change: the history of one outcome stays in one place.
- **D3. An owner is a role, not a person.** `Owner:` names `orchestrator`, `steward` or a stream owner role from the loop config; the alert goes to that addressee. An unknown role is a check finding.
- **D4. Watch 30 days after the tick.** The health pass runs each ticked probe once a day for 30 days, archived or not. The warm seed broke again within days of each landing (evidence 3); 30 days covers that window at about one probe-second per change per day.
- **D5. Only new drafts.** Approved text is never edited. The rule binds drafts created on or after the day it lands, read from `.openspec.yaml` `created:`.
- **D6. The first probe, `slot-builds`.** `packages/lagrange_loop/priv/probes/slot-builds.sh REPO` reads `_loop/slots/REPO-*/N/_build/test/lib` of the 3 newest seeded slots and counts the apps whose `ebin` is newer than the seed copy (the `ebin` of a dependency the seed holds). It prints `slot-builds REPO: K apps built in slots, newest seed KEY sealed AT` and exits 0 when K is 0. It reads files only.

## Risks / Trade-offs

- [A probe that cannot run read-only] -> the change says so in `Probe:` with `none: <reason>`, and the check accepts it only for `level: process` changes. A runtime fix with no probe is the case this change exists to stop.
- [A flaky probe] -> one alert item per change, revised in place (`coding-loop/FR-1617`). Two failures in a row are the signal, as for the nightly proof.
- [Load on the host] -> one bounded read-only command per change per day.
