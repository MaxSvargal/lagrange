## Why

The owner decided on 2026-12-04 (translated): "Running every prepush step past the first red is optional and depends on the task. For now do it that way by default, but agents must see each error at once so they start fixing it while the checks continue."

Today a run stops at its first red unless `GATEHOUSE_KEEP_GOING=1` is set (design.md, Evidence): the lane runner reads `System.get_env("GATEHOUSE_KEEP_GOING") == "1"` (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:640`), and a red of the prepush cheap stage, or a fast red, stops every other step "whatever `GATEHOUSE_KEEP_GOING` says" (`testing/FR-1308`, `packages/gatehouse/lib/gatehouse/gates/cheap.ex:35`). The server proof sets 0 since `bound-the-prepush-plan-and-stop-it-at-the-first-red` task 2.2 (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:196`). So an agent sees one red per pass of a 10 to 70 minute prepush, and the red it sees is printed among the step's output, with nothing it can read while the run goes on but the whole log.

This change supersedes the stop-at-first-red bullets of `bound-the-prepush-plan-and-stop-it-at-the-first-red` (the server proof's default of 0 in `deployment/FR-257`, and the run-wide stop of `testing/FR-1123` as the default) and the default of `testing/FR-1308` and `testing/FR-1073`: the stop stays, as an opt-in per run.

## Evidence

- 2026-12-10, orchestrator readings of the verdict stream on 178 and the prepush logs on 130: a healthy RESHER prepush
  takes about 3000-3700 s (`test-N` partitions 650-1164 s, `browser` about 773 s, `committed` about 680 s), so an agent
  that sees one red per pass waits up to an hour per red. Since 2026-12-06 prepushes started on 130 stalled about
  8000 s on a refused key before their first step (RESHER `0c2949aa` 7993 s, Lagrange `3f66f59c` 11929 s); the order
  of the levers is in `cut-the-prepush-wall-to-a-third`.

## What Changes

- **A gate keeps going past a red by default** (`testing/FR-1832`). `GATEHOUSE_KEEP_GOING` is 1 when unset: every step runs, each step's test lanes all start, and the cheap stage and fast reds of `testing/FR-1308` and `testing/FR-1321` stop nothing. A run opts out with `mix prepush --stop-at-first-red` (any `mix gatehouse.run GATE`) or `GATEHOUSE_KEEP_GOING=0`, which restores the stop rules as they are. The verdict stays red when any step was red, and the summary lists every red step.
- **Each red is reported the moment it lands** (`testing/FR-1833`). The gate prints `gatehouse: red STEP: <first failure line>` on stderr and appends one JSON line to `.gatehouse/reds.jsonl` in the work tree: `step`, `file` and `line` of the first `*_test.exs:N` it names, `failure` and `at`. A run's start empties the file and writes a `.gatehouse/.gitignore` naming it, where none is, so git never sees it. Through the loop host's mix shim the line streams back live already; the seat adds the file to the files it sends back, and the shim replaces the local copy with it.
- **The server proof keeps going by default** (`deployment/FR-257`, modified). `lagrange_loop_keep_going` defaults to 1 and `lagrange-prepush` falls back to 1; `--keep-going` and `--nightly` still set 1 over settings of 0.
- **The lane protocol tells an agent how to use it.** The `lagrange-lane-protocol` skill: start the prepush in the background with its output in a file, read `.gatehouse/reds.jsonl` (or grep the stderr lines) every few minutes, fix each red while the run continues, and rerun only the red steps with `mix gatehouse.step NAME` before the final run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: ADDED `testing/FR-1832` (a gate keeps going past a red unless the run stops at its first red) and `testing/FR-1833` (each red said and recorded as it lands). They change the defaults of `testing/FR-1073` and `testing/FR-1308` (unarchived changes `speed-up-the-dev-loop` and `stop-a-prepush-at-its-first-cheap-red`): their stop holds only under `GATEHOUSE_KEEP_GOING=0`, and `testing/FR-1308/S3` no longer holds.
- `deployment`: MODIFIED `deployment/FR-257`, the server proof keeps going unless its settings say 0.

## Non-Goals

- Streaming `reds.jsonl` from a seat while the run goes on. Through the shim the stderr line is the live channel; the file comes back when the command ends.
- The run-wide stop of waiting heavy work (`testing/FR-1123`) under `GATEHOUSE_KEEP_GOING=0`; it stays with `bound-the-prepush-plan-and-stop-it-at-the-first-red`.
- Rerunning only the red steps automatically; the agent runs `mix gatehouse.step NAME`.

## Metric

- Reds an agent sees per prepush pass: 1 now (the run stops), every red step after this change.
- Seconds from a red to its line on stderr and its row in `reds.jsonl`: the step's end, not the run's.

## Impact

- `packages/gatehouse`: `lib/gatehouse/reds.ex` (new), `lib/gatehouse/gates.ex`, `lib/gatehouse/gates/cheap.ex`, `lib/gatehouse/tests/lanes.ex`, `lib/mix/tasks/gatehouse.run.ex`; tests `keep_going_reds_test.exs` (new), `gates_cheap_stop_test.exs`, `lanes_stop_queue_test.exs`, `tests/lanes_test.exs`, `tests/risk_order_test.exs`.
- `packages/lagrange_host`: `loop_host` `defaults/main.yml`, `files/lagrange-prepush`, `files/lagrange-mix`, `files/lagrange-mix-seat`, `README.md`; tests `loop_host_mix_test.exs`, `loop_host_prepush_test.exs`.
- `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`.
- `openspec/changes/bound-the-prepush-plan-and-stop-it-at-the-first-red/proposal.md`: its stop-at-first-red bullets marked superseded.
