## Context

The daily sweep is `lagrange-scratch` (role `loop_host`, `deployment/FR-357`), one systemd instance per loop account. It sets a failing status for a path it cannot remove (kept, S4 of FR-357) and for a failed `gc`.

## Decisions

- D1: a checkout is gc-able when `mix.exs` exists in it. Anything else is skipped with a `<5>` notice naming the path, not counted as a failure. A directory that is a real Mix project but lacks the task (an old pin) still fails: that is a broken checkout a person should see.
- D2: the exit code does not read `gc`'s output. `gc` exits 0 for parked, interrupted and unclean entries and non-zero only through `Mix.raise` (other owners' files), which the sweep reports as it does now.

- D3: the bridge of 2026-11-25 (`diskfix2-1125`) did three things by hand. Unused tagged images: the sweep already runs `docker image prune --all --force --filter "until=<image_age>"` per account (`lagrange-scratch:68-69`, `deployment/FR-357`, 48h), so the draft requirement `testing/FR-1552` of `lane/diskgap-1125` duplicated it and is retired; the bridge only used 24h. Idle loop slot caches: drafts `drop-the-build-caches-of-idle-loop-slots-and-end-orphan-test-helpers` (`deployment/FR-594`) and `reclaim-the-build-caches-of-long-parked-worktrees-and-hold-new-runs-at-a-disk-floor` (`coding-loop/FR-817`) own it. Ended lane worktrees: `scr/001` of `keep-lanes-from-filling-the-disk` (`testing/FR-1060`, folded from `testing/FR-1553`).

## Evidence

MEASURED 2026-11-25 on 130.17.17.61, `sudo -n journalctl -u lagrange-scratch@dev1 -n 200`:

- 05:09:33 `** (Mix) The task "lagrange.loop" could not be found` / `Note no mix.exs was found in the current directory`, then `lagrange-scratch: gc failed in /home/dev1/loops/demo`; 05:09:54 `Main process exited, code=exited, status=1/FAILURE`. The same ended the run of 2026-11-24 05:07:28.
- `ls -a /home/dev1/loops/demo` lists `.git` and `mix.lock` only.
- The two other checkouts printed `removed branch ...`, `interrupted: ...` and about 90 `parked: run ...` lines and no failure; `lagrange-scratch@dev2` finished on 2026-11-23, 24 and 25.
