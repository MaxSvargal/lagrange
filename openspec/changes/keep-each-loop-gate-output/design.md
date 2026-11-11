## Context

`Gate.check/4` runs `mix gatehouse.run GATE --base BASE --json` with
`System.cmd`, parses the JSON step lines and returns findings; the
raw output is dropped. The loop's per-run files live under the host
profile's `root` (`HostProfile.turns_dir/1`, `worktrees_dir/1`).

## Decided

- **D1. Logs go to `<root>/gates/`**, a third sibling of `turns/` and
  `worktrees/`, from a new `HostProfile.gates_dir/1`. No config key.
  File name `<run8>-<gate>-<sha7>.log`, where run8 is the first eight
  characters of the loop or run id and sha7 the first seven of the
  tree's commit; a repeat run of the same triple appends a counter, so
  a second run never overwrites the first.
- **D2. `Gate.check/4` takes `log_dir:` and `run:` options.** It writes
  the whole output (`stderr_to_stdout`) after the command ends and adds
  `log: path` to the check. With no `log_dir:` it uses the tmp fallback
  of the proposal. The write is not allowed to fail the check: a write
  error leaves `log: nil` and the message says the log could not be kept.
- **D3. The tail is built in `Gate.parse/2`'s caller.** When `findings`
  would be the single "named no finding" row, its message becomes
  "the gate failed (exit N) and named no finding; last 20 lines:" plus
  those lines. A parsed finding set keeps its own messages.
- **D4. One event, `gate_run`**, recorded by the runner around each
  `st.check` call it already makes (task gate, finish gate), by the plan
  run for its check, and by the preflight for the base proof. Data:
  `gate`, `exit`, `duration_ms`, `log`. `Log.line/1` already prints every
  data key, so `mix lagrange.loop log` shows it with no change.
- **D5. Naming the log** is a suffix `(log: PATH)` on the message the
  runner already builds for a park, a land_red/fix finding list and a
  refusal; edits in preflight, watch and the other files the stabilize
  lane owns stay at a line or two.

## Risks

- Disk: a prepush log is some hundreds of kilobytes per run. `Gc` already
  prunes the profile's root; pruning gate logs older than the worktrees
  is left out until the size shows as a problem.
