## Why

`mix lagrange.loop inbox` printed the full command line of the process that holds the build lock: "waiting for the build lock of ..., held by process N: ..." followed by the BEAM's argv. The process-listing rule of every lane forbids printing process args, because a command line can carry paths of credential files and flags of other accounts' services. The line is built at `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:73` from `ps -ww -o command=` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:103`), as the approved `coding-loop/FR-509` says ("the holder's OS pid and command line").

Open drafts and approved changes checked first (`build lock`, `command line`, `process args`): `end-and-repair-parked-runs` and `keep-the-loop-checkout-ready-before-a-command-runs` (approved) own `coding-loop/FR-509`, the wait line itself; none limits what the line prints. This change narrows FR-509.

## Evidence

- MEASURED 2026-11-28 (RESHER inbox triage `~/lanes/rsinbox-1128.md`, section D8): the first lines of the `inbox` output of 2026-11-28 held the wait line for the build lock of `/home/dev1/loops/resher/_build/dev` with the holder's BEAM command line; the triager removed it from the copy and did not repeat it. The evidence is therefore reported, and the command line is deliberately not reproduced here.
- Code: `holder/1` returns `{pid, command}` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:26`), and `command/1` runs `ps -ww -o command=` (`lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:103`).
- Test of the old line: `lagrange@fc93b5d25:packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs:1` expects "the holder's pid and command line".

## What Changes

- **`coding-loop/FR-1610`: the build-lock wait line prints the pid and the command name only.** The holder is read with `ps -o comm=` (the executable's name, no arguments). The line reads `waiting for the build lock of KEY, held by process PID (COMM)`. No argument of the holder reaches any output, log or event.

## Non-Goals

- The timing of the line (10 seconds, then every 60) of `coding-loop/FR-509`.
- Hiding the pid or the lock path.

## Capabilities

### Modified Capabilities

- `coding-loop`: modifies `coding-loop/FR-509` (its "command line" becomes "command name") and adds `coding-loop/FR-1610`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/build_lock.ex`: every loop command that waits on the build lock (`lagrange@fc93b5d25:packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:308`).
  Cost: none; the line is shorter.
  Escape hatch: none; a person who needs the argv reads it by hand with the pid.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Wait lines that print holder arguments (2026-11-28) | 1 seen | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/build_lock.ex`, `packages/lagrange_loop/test/lagrange/loop/cli_build_lock_test.exs`.
