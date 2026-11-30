## Context

The train queue is `/home/dev2/orch/trainq.sh` on 130, tracked as `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` by `land-every-branch-through-a-platform-train-queue` (`deployment/FR-1624`, whose sandbox harness `packages/lagrange_host/test/loop_host_trainq_test.exs` covers the hotfix dry run). Its `hotfix` verb is the orchestrator's landing for urgent fixes. The check host 178 runs every gate through `lagrange-lane-gate`; a `step:affected` run there is the precommit's selected tests over the tree's diff against the mirror's main (its log prints "base: origin/main at SHA, the mirror of main").

This change was first applied to the host copy `/home/dev2/orch/trainq.sh` on 2026-11-29 by lane `lghotfixpre-1129` (backup `trainq.sh.bak-lghotfixpre`) and tested there in a sandbox; the tasks below carry the same behaviour into the tracked copy with tests in the repository.

## Evidence

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:1933` (`do_hotfix`): fetch, fast-forward or plumbing merge, push of main, then `hotfix_prove` in the background. No gate runs before the push.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:1924`: after its tries the prove ends `HOTFIX-UNPROVEN` and asks for a run by hand.
- `/home/dev2/orch/trainq/events.log` (host state, read 2026-11-29): 55 `HOTFIX` lines and 7 `HOTFIX-UNPROVEN` lines up to 13:40Z. At 11:06:06Z `HOTFIX-RED lgloadonly-1129 abe86bcaefdd`, whose log `/home/dev2/orch/hotfix-lgloadonly-1129.prepush.log` holds "fails alone: test/async_modules_test.exs:26"; at 11:29:06Z `RED train218-1129 ... class=real` with `CULPRIT-SEARCH ... tests=[test/async_modules_test.exs]`, then `BISECT` and `HELD-RED` of a lane that did not cause it. No line named main as red.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq:307`: `red_class` already knows, per failing-alone test, whether it is red on the train's base main (`red_base_known`); it only turns that into the class `base`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1175` (`refusal`): a heavy run is refused with 75 while the heavy seats are taken; `--wait` lifts only the load ceiling (measured by lane `lg178perf-1129`). `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1035`: the main prove of `deployment/FR-1678` (change `make-the-check-host-judge-each-tree-once`, its code on main, the change still a draft; this change builds on that code, not on the draft, so it does not depend on the draft) is only an attached prepush whose commit is the mirror's main tip; a hotfix check of a tree not yet on main is not one.
- Host sandbox run of the applied script (`/home/dev2/orch/lghotfixpre-1129-sandbox.sh`, a bare repository, its base clone and a stub gate): 34 of 34 checks pass on the new script; the backup script fails 19 of them.

## Goals / Non-Goals

Goals: no hotfix reaches main without a verdict of its merged tree; a hotfix or a prove never ends without a verdict; a red main is one line naming the test. Non-goals: the proposal's.

## Decisions

- **D1. The precommit's cheap route, `step:affected`, not the full prepush.** It judges the diff's selected tests and the precommit's steps in minutes, against the mirror's main. The full prepush still proves the landed main after, as before. `TRAINQ_HOTFIX_GATE` names another route (a `precommit` or `precommit-step:NAME`) when the gate names one.
- **D2. The merged tree is pushed as `hotfix/NAME`.** A plumbing merge commit exists only in the base clone; `--commit=SHA` needs the mirror to hold it. The branch also marks the run as a hotfix check for the gate (D4). It is deleted once the check ends, green or red; the hotfix's own branch is never touched.
- **D3. One retry loop for the check and the prove.** `hotfix_gate` calls the gate with `--wait`, reads main before and after each call, and returns only a verdict (0 or 1), `moved` or `stale`. Every other exit (75, 255, 2, 124, 129, 137) is tried again after `TRAINQ_HOTFIX_RETRY_S` (30), from the third try on every `TRAINQ_HOTFIX_WAIT_S` (300), with no cap; the third try in a row without a verdict logs `HOTFIX-WAIT` once. This is the loop lane `lg178perf-1129` gave the prove; the check reuses it instead of adding a second one, and `HOTFIX-UNPROVEN` goes away.
- **D4. The gate's priority is the main prove's, widened.** The lane gate already lets a prove of the mirror's main tip skip the light-seat rule and go first (`deployment/FR-1678`, its mark `lane-gate-REPO-main-prove`). A hotfix check is the same kind of run: the next main, judged once, that every lane waits for anyway. The task widens that one condition to "an attached prepush of the main tip, or an attached run of the tip of `hotfix/NAME` with the main tip as an ancestor", and the supersede rule to "main moved on from the main tip the run was claimed on". No second queue, no second mark.
- **D5. MAIN-RED from evidence the queue already has.** No new test run: a prove's failing-alone tests are main's own; a train's or check's failing-alone test counts when `red_base_known` says so. Once per repository, test and main commit (`main-red.tsv` beside `events.log`), so a learned base red does not alert on every train. The `redclass` verb, which is read only, has no base and writes nothing.
- **D6. Main moving during the check means checking again, when it touches the hotfix.** A green on a main that moved judged a tree that will not land; the verb merges onto the new main and checks again (`HOTFIX-RECHECK`), as it does when the push of main is refused. When none of main's new commits touches a file the hotfix brings, the green check stands (`HOTFIX-NORECHECK`, `deployment/FR-1683/S5`) and the full prove after the landing judges the merged main.
- **D7. A hotfix that changes a source rule is checked over the whole tree.** `step:affected` runs the source rules only over the diff, so a new rule that old files break is green there and red on main. When the merged diff touches a file the source rules are read from, the check also runs `step:source_rules` over the whole merged tree in the same seat (the route `TRAINQ_HOTFIX_GATE` names).
- **D8. At most two hotfix checks go first.** The two oldest waiting hotfix checks (by the push time of `hotfix/NAME`) take the main prove's place ahead of lane claims; any further one is claimed as any run, so a burst of hotfixes never starves the lane runs.

## Risks / Trade-offs

- [A flaky failure blocks a hotfix] -> the red names its tests; the orchestrator runs the verb again. The full prepush after a landing reruns alone as before.
- [No verdict for hours when 178 is down] -> accepted by the owner: never land unchecked. `HOTFIX-WAIT` says so once.
- [A busy main re-merges and rechecks many times] -> each recheck is one cheap run, logged; no cap, by the same rule.
