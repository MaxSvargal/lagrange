## Why

The owner, 2026-11-28 (translated): "Analyse the loop agents' work, fix all errors, resolve all problems, automate the processes. Apply all fixes as soon as possible."

On 2026-11-28 the train queue on dev2 (`~/orch/trainq/events.log`) wrote 38 LANDED, 40 RED, 12 HOTFIX-RED, 22 PIPE-VOID and 40 REQUEUED-HAND events (orchestrator count); 48 of them are RED or HOTFIX-RED lines of that day. A RED line reads only "lane-gate: run RUNID of REPO, gate prepush, tree SHA, exit 1 class=real": it names no step and no failing test, so a person opened a log for every red. The line is the lane gate's end line, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:575`, which carries the run, gate, tree and exit only. The loop's own verdict has the same defect: RESHER run 01fa302c of change 234 was parked "the gate failed and named no step, a harness fault" (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2758`) while its log `/home/dev1/loops/_loop/gates/57fdf830-precommit-e5e6b8e.log` shows six rows of `config/cyrillic_baseline.tsv` over `violations: 6`, the count a RESHER static step prints (line 53 of tools/gates/files.ex in the RESHER repository, see design.md, Evidence). `Gate.parse` reads only JSON step lines, a gatehouse summary line and a compile failure; anything else is a harness fault (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:766`).

Every one of the 33 run logs of those reds that 178 still holds shows its red step (lane lgredclass-1128, table `~/lanes/lgredclass-1128-reds.tsv`): 20 real, 6 base (main red, the train inherited it), 19 environment, 3 harness. One environment cause is the lane gate's own: `--commit=SHA` fetched once and refused with exit 2 a commit pushed a moment before the mirror held it (HOTFIX-RED rs137-1128, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:918`).

## What Changes

- **The lane gate names a red run's step (`deployment/FR-1626`).** Before its end line a red run's log gets one line `lane-gate: red step STEP: LINES`, read from the log: a gatehouse `red: STEP failed after` line and the first lines of its `STEP failed:` block, a refusal before the first step and its reason, the failed test lanes and the first failing test, or the rows above a product step's `violations: N` with the source they share. The end line keeps its form, which `Gatehouse.HeavyRun.Remote` and the train queue parse. The train queue's RED line can then copy the red line.
- **The loop's gate verdict names the step its log shows (`coding-loop/FR-1672`).** A red with no JSON step line, no summary line and no compile failure is a finding named by the same readings (and by the lane gate's red line) when its log shows one; it is a harness fault only when it shows none. A seat output run again here (`coding-loop/FR-796`) that still names no JSON step becomes the finding its red step names instead of a harness park.
- **`--commit=SHA` waits for the mirror (`deployment/FR-1627`).** A commit the mirror does not hold yet is fetched every `LANE_GATE_POLL_S` for at most `LANE_GATE_MIRROR_WAIT_S` (120) seconds before the exit 2 refusal.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1672` (added); it narrows the harness fault of `coding-loop/FR-525` and `coding-loop/FR-796` to a log with no red step.
- `deployment`: `deployment/FR-1626` and `deployment/FR-1627` (added) on the lane gate of `deployment/FR-370` and `testing/FR-1524`.

## Non-Goals

- The train queue's own RED text and class (`~/orch/trainq`, outside this repository): it should copy the red line; named in the lane's report as a follow-up.
- The causes outside Lagrange: RESHER's PostgreSQL deadlocks 40P01 between concurrent tests, memory kills 137 of test slices, a RESHER test that reads `RESHER_VAULT_KEY`, the esbuild colocated-hooks race, the empty bundle of a lane already landed (`lgtrain`), the train queue reading a green gate as red. They are follow-ups in the lane's report. Lagrange's own bundle already goes over a commit's parents when the base holds it (`packages/gatehouse/priv/mix/gate_slot.exs:1180`).
- The RESHER step name itself: a product step that prints `NAME: violations: N` is named NAME; RESHER's count line names no task, so its steps are named by their rows' source until it does.

## Metric

- Reds of 2026-11-28 whose RED text names their step: 3 of 48 (the readonly and cheap lines). Target: every red whose log shows a red step, 33 of the 33 logs of this day as replayed through the new reading.
- Loop parks "named no step, a harness fault" whose log shows a red step: at least 1 (run 01fa302c). Target 0.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: `red_step`, the cleanup's red line, the mirror wait.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`: the red step readings and `named/1`; `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the rerun's verdict.
- Tests: `packages/lagrange_loop/test/lagrange/loop/gate_red_step_test.exs` with the fixture `packages/lagrange_loop/test/fixtures/loop/gates/seat_output_cyrillic_rows.txt` (the 234 log's shape), and `packages/lagrange_host/test/loop_host_lane_gate_commit_test.exs`.
