## Context

`/home/dev2/orch/trainq.sh` (the input copy, 2172 lines, read 2026-11-28 with `sudo -n -u dev2 cat`) serves both repositories from one daemon under dev2. Its state is `~/orch/trainq` (Lagrange) and `~/orch/trainq/resher` (RESHER): `queue/`, `flight/`, `next/`, `half/`, `split/`, `culprit/`, `held/`, `landed/`, `fixforward/` and one `events.log`. It calls six companion files in `~/orch` by relative path (`lgtrain.sh`, `lgtrain-gate.sh`, `rehset.sh`, `rehset.exs`, `buildcopy.exs`, `trainq-send.sh`). The loop host's health pass (`coding-loop/FR-1616`) runs every two minutes; a root collector (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`) writes what the steward cannot read and `Lagrange.Loop.HealthPass` turns each finding into an alert item (`coding-loop/FR-1617`).

## Evidence

- The input copy: `sha256 7aa30e31d2edf9f99e07148320bcd0eeb7613fb1a4a6500e77fe9962c85258a1`, owner dev2, not under any git work tree; `ls /etc/systemd/system | grep -c trainq` printed 0 on 130 on 2026-11-28. Host state, outside this repository.
- `/home/dev2/orch/trainq/events.log` (read only, 2026-11-28): 2600 lines since 2026-11-24T15:33Z; 20 `DAEMON start` lines (5, 4, 3, 2, 6 per day from 11-24 to 11-28), each a start by hand; 117 `RED`, 53 `HELD-RED`, 8 `HOTFIX-RED`, 115 `NOFORM` lines.
- The last two `RED` lines of the log on 2026-11-28 (train154-1128 at 17:47Z, train157-1128 at 18:17Z) were each followed by a `HELD-RED` line holding one lane; the next lines naming those lanes are a person's hotfixes, read from git, not from any alert.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`: `findings/1` calls the steward, units, ticks and asks checks only; nothing reads the queue.
- shellcheck 0.9.0 `-S warning -x` on the input copy: 26 warnings, of kinds SC2046 (19), SC1090 (5), SC2045 (1) and SC2034 (1); none changes what a verb does on the inputs the queue gets.

## Behaviours of the input copy

Line ranges of `/home/dev2/orch/trainq.sh`; the tracked copy has each range one line later up to line 259 and six lines later after it (its line 2 is the added directive, `top_app` the added function; D2).

1. Usage and switch documentation, header comments (1-176).
2. Paths: `TRAINQ_SIM` sandbox root, `TRAINQ_DIR`, `TRAINQ_DRY`, `TRAINQ_LGTRAIN`, `TRAINQ_MAX_LANES` 3, the repository list (177-181).
3. Speed switches PARALLEL, REMOTE, SPECULATE, SAME_TICK, PRIORITY, CHEAP_APPROVED, PIPE, HALVES, GUARD, REDCLASS, CULPRIT, STATICRED, TOUCHED, OWNTRAIN, each 1 by default (182-191).
4. RESHER static-red signatures and probe gate (192-199).
5. MAXGATES=2, VM ceiling, memory reserve, gate ssh command, focus and probe ssh, remote steps, warm copy (200-215).
6. `repo_env`: per-repository queue root, base clone, train prefix, slot directories (216-227).
7. `ev`: the event line `UTC-TIME [resher: ]WORD TEXT` appended to `events.log` (228).
8. Hand-train detection, own-train exclusion (233-258).
9. Red log readers: product compile errors, alone reds, seat, failing tests, failed steps (259-281).
10. Red classes real, harness, flaky, base with learned base reds (282-318).
11. Harness fault detection and requeue up to two times (319-365).
12. Flight cleanup, back directory, entry naming, queue pick by priority, APPROVE and age, split-group pick (366-395).
13. `red_train`: static attribution, culprit search, bisect into split groups, or HELD-RED of one entry with red-alone.tsv (396-430).
14. Culprit search: alone tests, test paths, closure of each entry's diff, focused runs, eject by closure, focused or interaction, halves, selection-miss.tsv (431-616).
15. RESHER touched-test ejection (617-630).
16. RESHER static red: step signatures, findings, path attribution, probes, eject (631-816).
17. Closure refs and runs of `mix gatehouse.affected --dry-run` (817-864).
18. Focused runs on 178 (865-891).
19. The cheap check: scratch worktree, approve list applied by git plumbing, local and remote runs, culprit paths, timings (892-1121).
20. Background jobs: running, start, stop by process tree (1122-1136).
21. Speculative tag, cheap check start and verdict (CHEAPRED, CHEAP-SKIPPED) (1137-1195).
22. Rehearsal set: start, shortcut, approved records, touched scope, remote set, HELD when not computable (1196-1237, 1344-1434).
23. Rehearsal and train start through `lgtrain.sh`; gate counting (1238-1284).
24. Capacity guard on 178 seats and memory, WAIT-SEATS (1285-1322).
25. Train names, landed cleanup of worktrees and refs (1323-1343).
26. NOFORM once per reason; queue lock (1435-1441).
27. Train build: merge lanes onto the base, CONFLICT, FORMED (1442-1494).
28. Forming: pause file, hand train, split group first, settle wait 300 s and max wait 1200 s, at most 3 entries (1495-1527).
29. Speculation and the pipelined next train: SPEC-GO, SPEC-REDO, SPEC-VOID, PIPE-GATING, PIPE-GO, PIPE-VOID (1528-1689).
30. Checks step and flight step: REHEARSED, LANDED, DRY-LANDED, REQUEUED, RED, push refusals (1690-1752).
31. `tick`: intake, flight, half, culprit steps, same-tick forming, half takes the flight (1753-1792).
32. `do_add` and `do_priority`: entry files, QUEUED and PRIORITY lines, validation (1792-1819).
33. Intake of `refs/trainq-intake/REPO/ENTRY` tags from the mirror: INTAKE, INTAKE-DUP, INTAKE-REJECT (1820-1866).
34. Hotfix: fast-forward or plumbing merge, HOTFIX-CONFLICT, push without force, HOTFIX, REQUEUED-HAND of held reds the hotfix's tests explain, background prepush proof with retries, HOTFIX-GREEN, HOTFIX-UNPROVEN, HOTFIX-SUPERSEDED, HOTFIX-RED with a fix-forward item; `TRAINQ_DRY` prints the plan (1869-1958).
35. Verbs: add, priority, intake, status, express, hotfix, cheapcheck, rehsetcheck, rehsetlocal, seedbuild, warmsave, seats, redclass, redstats, closure, focusrun, staticcheck, staticprobe, tick, daemon, usage (1960-2143).
36. Hourly sweep of `_build` and `deps` of idle train worktrees, SWEPT (2145-2160).
37. Daemon: `daemon2.flock`, DAEMON start line with switches, a tick per repository every 60 s (2162-2172).

## Goals / Non-Goals

Goals: the queue is a tracked file a role installs, its daemon a unit that comes back by itself, its verbs under tests, and a stopped or stuck queue an alert. Non-goals: the proposal's.

## Decisions

- **D1. Depend on the platform changes, do not duplicate them.** `land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge` (approved; `coding-loop/FR-1621`, `FR-1622`, `FR-1629`, `FR-1647`), `carry-the-train-bridges-verbs-into-the-land-queue` (`coding-loop/FR-962`) and `keep-one-train-in-flight` (`coding-loop/FR-848` to `FR-852`) move the verbs into `mix gatehouse.land`. This change extends none of their requirements and adds no verb: it gives the bridge they retire a tracked home, a unit and an alert until then. Their retirement check (`coding-loop/FR-1629`) is the place that removes `lagrange-trainq`; this change adds no `depends_on` edge, because its slice runs on its own.
- **D2. The script unchanged, one directive line added.** Behaviour stays the input copy's: the tracked file differs by line 2, a file-wide `shellcheck disable` of the four warning kinds measured, and by one comment (of the lease-reap reading in `harness_fault`), which cited `coding-loop/FR-1595` (held by a lane branch, no spec) and now names that lane, so `cited ids` passes, and by two `kill` calls that signal the same process tree one pid at a time, each tested `-gt 0` first, so the group-kill guard of `ops/test/gates/group_kill_test.exs` passes, and by `top_app` and the path match of `test_path`, which find an app one directory under the repository root (deps and _build excepted) instead of naming `packages` and the product umbrella directory, so `host_package_names_no_product` (`deployment/FR-083`) passes with the same answers on both repositories; so the repository's shellcheck step passes without a rewrite of 26 lines that the platform retires.
- **D3. A system unit run as the account, not a user unit.** The role already writes system units (`lagrange_steward_unit_dir`); `User=` with `HOME` keeps `~/orch` and the account's ssh key for 178 as the hand-run daemon had them. `bash -lc` gives the login PATH the hand-run daemon had. `TRAINQ_DIR` is set to the default it would compute, so the state directory stays where it is.
- **D4. `KillMode=process` and a timer, not `Restart=always`.** The daemon starts trains, rehearsals and gates in the background and collects their exit files on later ticks; killing its control group on a restart would void each train in flight. The daemon exits 0 when another daemon holds `daemon2.flock` (the hand-run one until the orchestrator stops it), so `Restart=always` would loop; `Restart=on-failure` covers crashes and the timer (`OnUnitInactiveSec=5min`) starts it again after a clean exit, so the cutover is: stop the hand-run daemon, and within 5 minutes the unit holds the lock.
- **D5. The health row reads through a root collector.** The steward cannot read dev2's home; a second `ExecStartPre=+` collector writes `trainq.txt` (unit state, per-repository counts and slots, the last 2000 event lines) beside the units collector's files, so the units directory's stale check also covers it. The judgement is in `Lagrange.Loop.HealthPass.Trainq`, tested without a host.
- **D6. What counts as idle and as a follow-up.** Idle: queued entries (queue and split groups), no flight, next or half train, no culprit search, the oldest entry over 30 minutes old (the forming max wait is 20 minutes). A pause is still reported, with the pause file to remove. A `RED NAME` is followed up when a later line of its repository names NAME (BISECT, CULPRIT-SEARCH, REQUEUED-HARNESS ...) other than its own `HELD-RED`, or names the branch that `HELD-RED` held (QUEUED, SUPERSEDED, a HOTFIX of it). A `HOTFIX-RED` is followed up by a later `HOTFIX`, `HOTFIX-GREEN` or `LANDED` of its repository. Lines older than 24 hours are not judged.

## Risks / Trade-offs

- [The hand-run daemon and the unit both start] -> `daemon2.flock` admits one; the other exits 0 and logs nothing.
- [A red followed only outside the log (a person's decision in another file)] -> it alerts until a line names the train or its branch; the act says how to follow it up in the log (`trainq.sh add`, a supersede).
- [Reds older than 24 hours with no follow-up stop alerting] -> accepted: the alert was open for 23 hours; the window keeps the rollout from opening alerts for the week of history.
- [The tracked script and the input copy drift by hand edits] -> after the cutover the unit runs the tracked one; a hand edit of `/usr/local/bin/lagrange-trainq` is restored by the next converge.
