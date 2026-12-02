## Why

A loop counts as live while its row has no outcome. `HandBack` refuses
with "loop X of CHANGE is live" on that test alone
(`packages/lagrange_loop/lib/lagrange/loop/hand_back.ex:35-37`), and
`Reap` treats a running run as live the same way (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:5-8`).
`Gc.alive?/1` already tells a live loop from a dead one (systemd
`is-active`, else `kill -0`, `gc.ex:412-430`), but only `gc` asks it.

## Evidence

- Loop 77ae48c2 on 217: its process exited at 17:42 with no outcome; the
  row stayed live, `resume --change` refused, and it was ended by hand at
  18:43 (`loop_ended by=orchestrator reason=process exited at 17:42
  without an outcome`): 61 minutes of an idle slot and a stalled change.

## What Changes

- **A loop with no process is ended** (`coding-loop/FR-1985`): hand-back,
  resume and the watch's start check ask `Gc.alive?/1`; a loop with no
  outcome whose process is gone is ended `orphaned` with the time its
  process was last seen, and the command goes on.

## Non-Goals

- Restarting the orphaned change: `resume-a-loop-a-watch-restart-orphaned`
  does that.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1985` (added).

## Metric

- Minutes from a loop process's exit to its row ending: 61 for 77ae48c2;
  target at most one watch tick, falsified by a `resume --change` that
  answers "is live" for a loop whose process is gone (`coding-loop/FR-1985/S1`).

## Impact

- lagrange_loop: `lib/lagrange/loop/hand_back.ex`, `lib/lagrange/loop/reap.ex`, the watch's start check.
