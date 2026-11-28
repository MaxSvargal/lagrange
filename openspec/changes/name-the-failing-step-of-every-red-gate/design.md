## Context

A gate run on 178 goes through `lagrange-lane-gate` (`deployment/FR-370`): the entry runs the gate in a seat, writes the run log, and on its end prints "lane-gate: run ID of REPO, gate GATE, tree TREE, exit N" (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:575`). The train queue copies that line into its RED event. The loop reads a gate's output with `Lagrange.Loop.Gate.parse/2`: JSON step lines, else the gatehouse summary line, else a compile failure, else a harness fault (`coding-loop/FR-525`), or seat output when a lane gate seat ran it (`coding-loop/FR-796`), which the runner runs again here and parks as harness when it still names no step (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2009`).

## Evidence

- `sudo -n -u dev2 grep -E '^2026-11-28T\S+ (resher: )?(RED|HOTFIX-RED) ' /home/dev2/orch/trainq/events.log`: 48 lines, 21 Lagrange, 27 RESHER; 33 name a run id.
- `ssh gate@178.172.172.255 lagrange-lane-gate REPO attach RUNID` for each of the 33 run ids printed its whole log. Lagrange logs name the step in `red: STEP failed after` and the `STEP FAILED` table; RESHER logs name test lanes (`test-5of8 FAILED (2), full log at ...`) or, for a static step, rows over `violations: N` with no step name.
- The 234 log `/home/dev1/loops/_loop/gates/57fdf830-precommit-e5e6b8e.log`: line 2 the seat line, lines 135 to 140 six `config/cyrillic_baseline.tsv: ... raised to N from M on the base branch` rows, line 141 `violations: 6`. The loop parked it a harness fault.
- The classification of all 48 reds, with step, first failing line and cause: `~/lanes/lgredclass-1128-reds.tsv` (lane lgredclass-1128). Totals: real 20 (Lagrange 9, RESHER 11), base 6 (5, 1), environment 19 (5, 14), harness 3 (2, 1).
- The environment reds by cause: load timeouts and overload flakes 5, PostgreSQL deadlock 40P01 between concurrent RESHER tests 3, memory kill 137 of a test slice 2, a memory-measuring RESHER test 1, a seat's base moved during the run (`prepush refused before its first step: the base is not the mirror's`, `packages/gatehouse/lib/gatehouse/base_refresh.ex:29`) 3, rootless docker port bind race 1, mirror not holding a just-pushed commit 1, a RESHER test reading `RESHER_VAULT_KEY` 1, esbuild colocated hooks 1, a test slice exit 1 with no failing test 1.
- rs137-1128 HOTFIX-RED: "the mirror did not hold 98d3675c6 yet, exit 2"; the entry fetched once and refused (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:918` on the base fetched once then `die`).
- train157-1128 RED: `fatal: Refusing to create empty bundle`, from the train queue's own `git bundle create refs/remotes/origin/main..REF` after the hotfix lgsteward-1128 had landed the train's only lane; Lagrange's own bundle goes over a landed commit's parents (`packages/gatehouse/priv/mix/gate_slot.exs:1180`).

## Goals / Non-Goals

Goals: a red names its step and first lines wherever its log shows them, at the lane gate and in the loop. Non-goals: the proposal's.

## Decisions

- **D1. A separate red line, not a longer end line.** `Gatehouse.HeavyRun.Remote` matches the end line to `exit (\d+)$` and the train queue to `, exit [0-9]+$`; a line before it keeps both parsers and is copied by every attached client and by `attach`.
- **D2. The readings, in order:** the lane gate's red line; a gatehouse `red: STEP failed after` line with its `STEP failed:` block (run banners and the bare `STEP:` header skipped); `** (Mix) GATE refused before its first step: WHY` with the `prepush:` line above it; the failed test lanes with the first `1) test` and its next two lines; the last `violations: N` with the rows right above it that share the last row's source (the text before its first `: `), up to six in the loop and three in the line. The first that matches names the step. A bare `** (Mix)` line is not a step (an application that cannot start stays a harness fault, `coding-loop/FR-525/S4`).
- **D3. The step of a product's count.** `NAME: violations: N` names NAME; otherwise two or more rows sharing a source without spaces name that source (the 234 log names `config/cyrillic_baseline.tsv`), else the count line itself.
- **D4. Seat output keeps its rerun.** `coding-loop/FR-796` runs a seat's unnamed red again here; `Gate.parse` keeps `seat_output` and adds `red_step`, and `Gate.named/1` turns the rerun's still-unnamed seat output into its finding, or harness when there is no red step. A seatless unnamed red is named directly.
- **D5. The mirror wait.** 120 s, polled at `LANE_GATE_POLL_S`, printed once to stderr; the bound and the refusal stay, so a commit that is never pushed still exits 2.

## Risks / Trade-offs

- [A product step whose rows share no source] -> it is named by its count line (`violations: 1`) and its rows still reach the coder; better than a harness park.
- [A red line that misreads a log] -> the line is advice for a reader; the exit and the verdict are unchanged.
- [The loop's coder gets a finding it cannot fix (a branch behind main judged by main's newer baseline, the 234 case)] -> the rows say "on the base branch"; the runner's repair rounds bound it as for any finding.
