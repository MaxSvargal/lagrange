## Why

The whole proof of `main` (`lagrange-green`, which starts and waits on a `lagrange-prepush-<sha8>` unit) starts only from `lagrange-green-full.timer` at 03:00 UTC (`deployment/FR-295`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:168`) and by hand. `stabilize-the-loop-and-main-gate` removed the proof after each push and its queue, since a landing proves its merged tree before it pushes; a push outside a landing, a stopped proof or a red night now waits for the next night, and a tip that moves at 04:00 waits a day for a verdict. The filler's prove job (`deployment/FR-1589`) proves a tip without a whole verdict at idle time, but only on a host of kind `check` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/filler.yml:5`).

A proof that a stop ends counts as red. `lagrange-green` treats every non-zero exit of the prepush it waits on, but 124 (`deployment/FR-2217`), as a failure and writes `failed` to `lagrange-green-full` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:96`); a tip that file names is never proved again (`lagrange-green:53`). A `systemctl stop` of the service so marks main red with no defect found, until a person starts the proof again.

## Evidence

Read on 217 on 2026-12-07 with read-only ssh:

- `lagrange-green-full.timer` fires at 03:00; the journal shows the proof started by hand at 09:42 and 12:15.
- At 12:13:05 a stop of `lagrange-green-full.service` timed out ("State 'stop-sigterm' timed out. Killing ... Failed with result 'timeout'"); a person started it again at 12:15:04.
- The mirror's `lagrange-green-full` holds `45534ad7... failed`, and the mirror has no `refs/heads/green`.
- 217 is not a `check` host and runs no filler timer.
- Dropped from the gap as approved: the proof does not run in the loop's checkout. `PREPUSH_CLONE` is `/home/loop/prepush/lagrange` and the unit `lagrange-prepush-cd64b24b` has `WorkingDirectory=/home/loop/prepush/lagrange`; `~/loops/lagrange` is detached because the loop follows `main` itself, and its reflog moves through the day.

## What Changes

- **A move of main starts its whole proof, debounced (`deployment/FR-2221`).** Where the role installs `lagrange-green-full` (`deployment/FR-1526`), it also installs `lagrange-green-move.timer`, every `lagrange_loop_green_move_minutes` (default 5). Its service runs `lagrange-green --quiet-for SECONDS` per prepush row, which proves the mirror's `main` tip only when that tip has no line in `lagrange-green-full` and has been the tip for at least `lagrange_loop_green_quiet_s` (default 600). The lock of `lagrange-green` keeps one proof per repository at a time, and a busy proof is never queued behind: the next tick proves the newest tip. The nightly timer stays as the floor, and the filler's prove job on a check host goes on as before.
- **A proof a stop ends is no verdict and is proved again, a bounded number of times (`deployment/FR-2222`).** `lagrange-green` traps a stop: it cancels the prepush it waits on, writes neither the red marker nor `lagrange-green-full`, leaves `green`, and exits 75, as for 124. A prepush that ends with 130 (cancelled), 137 or 143 (killed) is no verdict too. Each such end of one tip counts in the mirror's `lagrange-green-stops`; past `lagrange_loop_green_stop_retries` (default 3) the tip gets the line `stopped N times` in `lagrange-green-full`, which is not a red verdict, and the next tip is proved as usual. The service's `TimeoutStopSec` covers the cancel.

## Non-Goals

- A checkout of its own for the proof: the proof already runs in the prepush clone, apart from the loop's checkout.
- A proof per push, or a queue of tips: only the newest quiet tip is proved.
- Changing the filler's idle rules or where green moves (`deployment/FR-1527`, `deployment/FR-1950`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2221` and `deployment/FR-2222`.

## Metric

- Hours a main tip waits for a whole verdict on 217: up to about 23 before this change (nightly only). Target under 2, read from the tip's push time against its line in `lagrange-green-full`.
- Tips marked `failed` by a stop: not counted before. Target 0, read from `failed` lines whose run's journal shows a stop.

## Impact

- `lagrange_host`: `files/lagrange-green` (`--quiet-for`, the stop trap and the stop count), `tasks/green_full.yml` and two new templates `lagrange-green-move.timer.j2` and `lagrange-green-move.service.j2`, `TimeoutStopSec` on `lagrange-green-full.service.j2`, `defaults/main.yml`.
- No resource or migration.
