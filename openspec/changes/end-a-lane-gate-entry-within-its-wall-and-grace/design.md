## Context

A lane-gate entry (`deployment/FR-370`) runs a bundle's gate in a seat's
unit. Its three processes share the SSH session's output: the entry itself,
the copier that sends the run log to the client (`copy_log`) and the client
watchdog that sends ALRM at the wall time and USR2 when the client is gone
(`watch_client`). sshd closes the channel only when every holder of that
output has closed it. Today the entry's EXIT trap, `cleanup`, does the whole
end, and it does it in this order: reset HUP, INT and TERM to their default,
stop the watchdog, stop the unit and wait for `systemd-run`, write the
verdict line and the exit, stop the copier, move the log, restore the
clone, remove the lock.

## Evidence

MEASURED 2026-11-24 by the orchestrator on 178.172.172.255 as `gate`
(agents writing this change may not log in to 178; the figures are the
orchestrator's):

- A `lagrange-lane-gate resher precommit` entry started 03:14:20 +03, pid
  3671385, with a child 3671546 looping `sleep 5`, standard output a pipe,
  for a RESHER lane bundle.
- Its run log ended at 04:19 +03 with two `SIGTERM received - shutting
  down` lines, after the precommit wall time of 3600 s
  (`lagrange_loop_lane_gate_max_seconds.precommit`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:146`)
  and near 03:14:20 plus 3600 s plus the grace of 300 s. No `ran over its
  wall time` line and no exit line were written.
- Before that the run had rerun its failed tests alone. Its log says
  "passes alone 3 times, failed under load" for two RESHER tests,
  access_matrix_test.exs line 18 under test/ash_way and liveness_test.exs
  line 224 under test/resher_web/shell.
- The client on 130.17.17.61, `ssh gate@178 lagrange-lane-gate ... <
  bundle`, waited 2 h 18 min with no output until the orchestrator killed
  it (exit 255). The server process was still alive at 06:46 +03.

Read on main `526adf831cb9`, and reproduced on 130.17.17.61 with two small
bash scripts that copy the shapes, not the entry itself:

- `cleanup`'s `trap - EXIT HUP INT TERM`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:469`)
  comes before its blocking steps. A copy with the same traps got ALRM, went
  into a 5 s cleanup, then got TERM: it died at once without writing its
  end line, and its background copier loop was still alive afterwards.
- `stale`'s third test counts from `$lk/started`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:218`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:222`),
  written at `take_seat`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:581`).
  The deadline counts from just before `systemd-run`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:748`),
  after the mirror fetch, the bundle fetch, the checkout and the clean.
  The unit's `RuntimeMaxSec` of the wall time plus the grace counts from
  the unit's start too. So the window in which another claim may SIGTERM the
  holder opens while the holder's own grace still runs.
- `set -o pipefail` with `trap '' PIPE`: `tail -c +1 big | head -c 10`
  exits 1 (`tail: error writing 'standard output': Broken pipe`), so
  `copy_log`'s `|| { : > "$gone_mark"; exit 1; }`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:266`)
  fires whenever the log grew between `wc -c` and `tail`. A busy test log
  grows all the time.

What the measured run most likely did, given that code: the entry got ALRM
at its deadline and went into `cleanup`. `systemctl --user stop` sent the
unit's two BEAMs their SIGTERM and waited for them to shut down. About
3900 s after `started`, another RESHER claim found the seat stale and sent
TERM to the entry, which died with HUP, INT and TERM at their defaults,
before the verdict line. The copier was left; its log no longer grew, so it
never wrote, never failed and never ended, and it kept the session's output
open. Not confirmed on 178: whether pid 3671385 at 06:46 was the entry or
its copier (parent 1). Both readings end in the same fix: a TERM in
`cleanup` must not cut the end short, and nothing of the entry may outlive
the grace.

## Decisions

### D1. The end keeps its traps

`cleanup` replaces `trap - EXIT HUP INT TERM` with traps that record the
signal (`late=TERM`) and go on. The exit status is the first verdict: 124
for the wall time, 129 for a gone client, 143 for a TERM in the main wait.
A second signal changes nothing. Only SIGKILL can end the entry early, and
`deployment/FR-562` covers that case.

### D2. The verdict goes first

At ALRM and USR2 the entry appends its end line to the run log and writes
the exit to `$lock/exit` before it stops anything. The copier sends the
line on its next poll, an attached client reads the exit, and the line is
in `lane-gate-REPO-N.last.log` even if the stop below is cut short.

### D3. The stop is bounded

The unit is stopped with `systemctl --user stop` in the background, polled
for at most half the grace, then `systemctl --user kill --signal=KILL` and
`systemctl --user reset-failed`. `wait "$child"` is polled the same way, and
`systemd-run` is sent KILL when it is still there after the bound. There is
no `timeout` binary: the role's tests run on macOS. So the entry's end,
from the deadline to its exit, takes at most the grace.

### D4. No helper holds the client's output

The watchdog's and the copier's `sleep`s run with their output on
`/dev/null` and are waited for in the background, so a TERM ends their
shell at once and no `sleep` holds the session's output. The entry kills
and reaps both helpers before it exits. Only the copier writes to the
client, so once it is reaped, the entry's own exit closes the last copy.

### D5. The run's clocks decide staleness

The run writes `$lock/deadline` beside `started`. `stale` counts the wall
time plus the grace from the deadline when it is there, and from `started`
for a holder from before this change. `free_holder` keeps its TERM, its
grace wait and its KILL.

### D6. Only a failed client write is a gone client

`copy_log` reads with `{ tail -c +"$((off + 1))" "$log" 2>/dev/null || true; } |
head -c "$((size - off))"`, so the pipeline's status is `head`'s, and `head`
fails only when its write to the client fails.

Rejected: `setsid` for the helpers with a group kill (a group signal from
the entry still needs the entry alive, which D1 gives anyway); a wall time
on the copier (the heavy wall is 4 h; it would not end a leftover sooner).

## Risks

- A BEAM that needs more than half the grace to stop gets KILL. Accepted:
  the run is already over its wall time and its verdict is written.
- D1 makes an entry deaf to a TERM sent to end its cleanup early. The
  bound of D3 replaces that; an operator still has SIGKILL.
