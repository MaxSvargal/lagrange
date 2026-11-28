## Why

A lock file that names an OS pid is held for as long as that pid is alive, and the gates and the loop decide "alive" two ways. Three holders record the process's start time and compare it (`ps -o lstart=`): the heavy-run queue (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:459`), the land lock (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/lock.ex:122`) and the loop's reaper (`packages/lagrange_loop/lib/lagrange/loop/reap.ex:208`). The others ask `kill -0 PID` only: the hand-back slot (`packages/gatehouse/lib/gatehouse/handback/slot.ex:167`), the test tmp dir (`packages/gatehouse/lib/gatehouse/tests/tmp_dir.ex:63`), `gc` (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:414`), the warm build (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:493`) and the watch's owner check (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1671`).

After a crash or a reboot the OS hands the dead holder's pid to an unrelated process, and a `kill -0` lock stays held by it: a slot no lane can take, a warm build nobody refreshes, a tmp dir `gc` never frees. Two approved changes add more pid holders, a waiter with a start time (`admit-a-starved-heavy-run-within-a-bound`) and a slot hold file (`hold-a-slot-by-its-live-taker-and-return-it-only-by-its-owner`), so this change waits for both and then gives all of them one rule.

## What Changes

- `Gatehouse.PidLock` holds the rule: `holder/1` is an OS pid with its start time, `alive?/1` is true only while that pid runs with that start time. A holder recorded before this change, a pid alone, is checked with `kill -0` as today.
- Each holder above records and checks through it. Their file formats keep the fields they have and gain the start time where they lack it.

## Non-Goals

- Holders that are not OS pids: systemd units (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:401`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1668`) and the MCP server's remote rows (`packages/lagrange_loop/lib/lagrange/loop/mcp.ex:216`).
- `flock`-style kernel locks. A file the loop reads after a reboot must say who held it.

## Impact

- `packages/gatehouse`: new `pid_lock.ex` and its test; `handback/slot.ex`, `heavy_run/queue.ex`, `tests/tmp_dir.ex`.
- `packages/gatehouse_openspec`: `land/lock.ex`.
- `packages/lagrange_loop`: `gc.ex`, `reap.ex`, `warm.ex`, `watch.ex`.

## Consumers

- RESHER: `.gatehouse.exs` runs the gates and `config/config.exs` runs the loop; a lock left by a crashed process is freed after a reboot even when its pid is reused.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: `.gatehouse.exs` runs the gates, as above.
  Cost: none.
  Escape hatch: none needed.
