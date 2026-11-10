## Context

`lagrange-green.path` is the only trigger of `lagrange-green.service` (`deployment/FR-262`). systemd leaves a path unit that is triggered while its service is running or activating with no new trigger afterwards, and a watch can be lost across a unit reload, so one inotify event is not a safe sole trigger. The service reads the request only for a nonempty sha and `lagrange-green` proves the mirror's tip, so any start is safe.

## Decisions

### D1. A timer on the existing service

`lagrange-green.timer` has the name of the service, so it starts that service with no `Unit=`. The hook stays as it is. `OnCalendar=*:0/10` needs no state; `OnUnitActiveSec` would never fire for a service that was never started.

### D2. The no-op is already there

`lagrange-green` exits 0 before a proof when `green` equals or descends from the tip or the marker names it, and a start while a proof runs is merged by systemd into the running job. No new skip logic is added.

## Enforcement

- `deployment/FR-262/S11`: `packages/lagrange_host/test/loop_host_green_retry_test.exs`: the converge writes and links the timer and settles; the service's real `ExecStart` proves a tip whose request was never acted on, starts nothing on a repeat, on a failed tip or without a request.
