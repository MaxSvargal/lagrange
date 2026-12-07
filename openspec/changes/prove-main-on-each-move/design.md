## Context

`lagrange-green MIRROR HELPER [REPO]` reads the mirror's `main`, exits 0 when `lagrange-green-full` already names that sha, takes the lock `lagrange-green.lock.d` (a dead holder's lock is removed), starts `HELPER main SHA --nightly` and waits on it with `HELPER --wait`. A pass writes `passed`; 124 exits 75 with no verdict (`deployment/FR-2217`); every other non-zero exit writes `failed` and the red marker. `lagrange-green-full.service` runs it once per prepush row, from the 03:00 timer (`deployment/FR-295`), on the hosts `deployment/FR-1526` names. `lagrange-filler` on a check host runs the same proof at idle time for a tip without a whole verdict (`deployment/FR-1589`). `lagrange-prepush --cancel` stops a running prepush and records 130.

## Decisions

### D1. Quiet tip, not every push

`lagrange-green --quiet-for SECONDS` keeps `lagrange-green-seen` in the mirror: the sha it last saw as `main` and when it first saw it. A tip seen for the first time is recorded and not proved; a tip seen at least SECONDS ago is proved as today. A tip `lagrange-green-full` names exits 0 before that, so a red tip is not proved again by the move timer.

### D2. A timer beside the nightly one

The role writes `lagrange-green-move.timer` (`OnUnitActiveSec` of `lagrange_loop_green_move_minutes`) and `lagrange-green-move.service`, one `ExecStart=-` per prepush row like the nightly service, with `--quiet-for {{ lagrange_loop_green_quiet_s }}`, on the same hosts and under the same `when` as `lagrange-green-full`, and removes them where it removes those. Both services share the lock, so one proof per repository runs at a time; a tick that finds the lock held by a live proof exits 0.

### D3. A stop is no verdict

`lagrange-green` traps `TERM` and `INT`: it runs `HELPER --cancel SHORT` for the prepush it waits on, prints `stopped, not a verdict`, writes nothing, and exits 75. A `--wait` exit of 130, 137 or 143 is handled the same way, without the cancel. `lagrange-green-full.service` and `lagrange-green-move.service` get `TimeoutStopSec=120` and `SuccessExitStatus=75`, so a stop ends in the trap, not in a kill. A proof killed outright writes nothing either; the next start removes its dead lock.

### D4. The stop count bounds the retries

Each no-verdict end by a stop adds one to the tip's count in `lagrange-green-stops`. When the count passes `lagrange_loop_green_stop_retries`, `lagrange-green` writes `stopped N times` for the tip to `lagrange-green-full` and leaves the red marker and `green` alone; the tip is not proved again and the next tip is. A 124 end does not count: `deployment/FR-2217` keeps it a plain retry.

## Risks / Trade-offs

- More whole proofs on the proving host: at most one per quiet tip per repository, and none while one runs. `stabilize-the-loop-and-main-gate` dropped the proof after each push with its queue and retries; this draft has neither, only one proof of the newest quiet tip.
- A tip that stays red is proved once until main moves; the nightly run skips it too, as today.

## Migration Plan

Converge the hosts that prove green; the move timer starts with the next converge. The `failed` line a stop wrote for `45534ad7` stays until main moves.

## Open Questions

None.

## Forward review

### Related changes

- `prove-green-only-on-the-check-host` (`deployment/FR-1526`, `FR-1527`): the hosts that prove; the move timer follows them.
- `report-a-whole-proof-cut-short-as-no-verdict` (`deployment/FR-2217`): the 124 rule this draft extends to a stop.
- `fill-a-check-hosts-idle-capacity-at-low-weight` (`deployment/FR-1589`): the idle prove job on check hosts; it shares the lock and the skip of a proved tip.
- `move-green-to-the-tree-a-train-proved` (`deployment/FR-1950`): green moves with the train; this proof stays the floor.
- `stabilize-the-loop-and-main-gate`: removed the per-push proof; this draft brings back one proof per quiet tip.

### Options

Two-way door: running the filler's prove job on every proving host: rejected, the filler waits for idle time and is meant for check hosts; a post-receive start: rejected, it was removed with its queue.

### Load and time budget

A timer tick every 5 minutes reads one ref and one file per repository; a proof costs what the nightly one costs.

### Complexity

O(prepush rows) per tick.

### Resource bounds

One proof per repository at a time; stops of one tip retried at most `lagrange_loop_green_stop_retries` times.

### Recursion and re-entry

None.

### Failure and degraded mode

When `lagrange-green-seen` cannot be written, `--quiet-for` proves nothing and says why; the nightly proof still runs.

### Security and tenancy

Runs as the prepush account on its own mirror, as today.

### Public interface

`lagrange-green --quiet-for SECONDS`; role variables `lagrange_loop_green_move_minutes`, `lagrange_loop_green_quiet_s`, `lagrange_loop_green_stop_retries`; the `stopped N times` line.

### Observability

The `stopped, not a verdict` line in the journal; `lagrange-green-stops` and the `stopped` line in `lagrange-green-full`.

### Second and third step

The health pass names a tip with a `stopped` line as no verdict, apart from a red main.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:53`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:85`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green:96`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/filler.yml:5`,
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:168`.
