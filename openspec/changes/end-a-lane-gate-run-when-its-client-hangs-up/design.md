## Context

`lagrange-lane-gate` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
`deployment/FR-370`, `deployment/FR-422`) is started by a workstation as
`ssh HOST lagrange-lane-gate REPO [GATE] < BUNDLE`, from
`Gatehouse.GateSlot.Offload` (`priv/mix/gate_slot.exs`) and
`Gatehouse.HeavyRun.Remote.run/2`. Today it:

1. takes a seat by `mkdir` of `lane-gate-REPO-N.lock` and writes its own
   pid there; `reclaim` frees a seat only when that pid is dead;
2. reads the bundle, checks it out in the seat's clone, writes
   `holder` (`tree T from IP since TIME`);
3. starts `systemd-run --user --pipe --wait --collect ... < /dev/null &`
   and `wait`s for it; traps HUP, INT and TERM to stop the unit and
   restore the clone.

What happens when the client goes (inferred from the source and from how
OpenSSH and systemd behave; task 1.1 reproduces it on dev1 before any code):

- `ssh HOST CMD` allocates no terminal. SIGHUP comes from a terminal's
  hangup, and sshd sends no signal to a non-terminal session's processes
  when the channel closes. The trap on HUP never runs. The incident's
  processes had parent pid 1, the mark of a session process that exited
  and left its child behind.
- With `--pipe`, `systemd-run` passes its own descriptors to the unit, so
  the gate writes straight into the session's pipe. Once sshd is gone, the
  writes fail with EPIPE, and a service ignores SIGPIPE by default
  (`IgnoreSIGPIPE=yes`), so the gate does not die of them. A BEAM keeps
  running when its standard output fails.
- `systemd-run --wait` waits for the unit on the bus and reads nothing.
- When the client's network goes without a close (a sleeping Mac), sshd
  ends the session after `ClientAliveInterval 300` x `ClientAliveCountMax 2`
  (role `access`, `files/00-product-hardening.conf`), up to 10 minutes,
  and then the same as above holds.

So the holder pid stays alive, `reclaim` sees a held seat, and the seat
stays held until the gate ends by itself. On 2026-11-19 neither run had
ended after 4 hours.

The second run on the same tree came 15 minutes after the first. A likely
cause is a client killed and rerun (an agent's 10-minute foreground
timeout on `mix precommit`), which sent the same tree again. The entry
does not look at the running seats' trees before taking a free one.

## Measurements

- Observed 2026-11-19 on dev1 by the orchestrator (`ps`, `systemctl --user`):
  units `lagrange-lane-gate-lagrange-1` and `-2`, started 14:33 and 14:48
  MSK, both on tree `ecfe79d7`, both running `mix deps.get && mix
  precommit` after 4 hours; both entry processes with parent pid 1; every
  other lane's remote run refused with exit 75.
- MEASURED 2026-11-17 on dev1 (`route-heavy-runs-to-the-seat-that-finishes-first`,
  proposal): a prepush of `land/1116a` took 111 min.
- The duration of a lane-gate precommit on dev1 is not measured: nothing on
  the host records it. Task 1.2 measures it before the defaults of D5 are
  written into the role.

## Decisions

### D1. The entry owns the client's descriptor, the unit writes a log

The unit keeps `--pipe --wait`, but `systemd-run`'s standard output and
error are redirected to `$lock/run.log` and its input to `/dev/null`, so
the unit writes the file and never the session's pipe. A copier process of
the entry sends the log to the entry's standard output: every
`LANE_GATE_POLL_S` it writes the bytes between its last offset and the
file's size, and once the run ends it drains the rest and stops. It is a
separate process so that a write blocked on a full SSH window never blocks
the watchdog of D2. The copier uses only `wc -c`, `tail -c +N` and
`head -c N`, which GNU and BSD both have, because the role's tests run the
entry on macOS and the host runs it on Linux; `tail -f --pid` is GNU only.

Keeping `--pipe --wait` keeps the exit status that `systemd-run --wait`
already returns and the check `pipe=1 wait=1` in the test of
`deployment/FR-370/S2` true. The unit's command also writes its exit to
`$lock/exit` so an attached entry (D3) reads it.

Rejected: `StandardOutput=file:` properties instead of the redirect (the
same effect, but the stubbed `systemd-run` of the tests would have to learn
it, and `--pipe` would then fight it); keeping the pipe and adding
`IgnoreSIGPIPE=no` (a gate killed by its first write into a dead pipe, but
a quiet gate still runs on, and a sleeping client still blocks it).

### D2. The client is the SSH session process, watched by polling

At the claim, the entry walks its ancestors with `ps -o ppid= -o comm=`
and records the nearest one named `sshd` or `sshd-session` (OpenSSH 9.8
and later) in `$lock/client`, else its parent. A watchdog process polls
every `LANE_GATE_POLL_S` (5 s): the client is gone when `kill -0` fails on
the recorded pid or that pid is no longer among the entry's ancestors (pid
reuse cannot bring a reparented entry back under it). The copier's exit
before the run's end, from a failed write, also marks the client gone.

The walk is needed because the account's shell may not `exec` the command:
then the parent is a shell that waits for the entry and never exits by
itself, and polling the parent would miss the hangup. A session with no
sshd ancestor, as in the tests, falls back to the parent.

The trap on HUP stays: a session with a terminal (`ssh -t`, a person at
the host) still gets one.

Rejected: a heartbeat line every N seconds (it changes the output both
clients parse and a quiet write into a live but full window blocks rather
than fails); `poll()` for POLLERR on the pipe (no shell tool does it, and a
helper binary is new tooling to install); lowering sshd's alive interval
alone (it shortens the half-open case but does not reach the entry).

### D3. A second claim of a running tree attaches

The bundle is now read before the seat is taken: the entry writes it to
`$LANE_GATE_LOGS/lane-gate-REPO-incoming-PID.bundle`, fetches it into the
first seat's clone under `refs/lane-gate/probe-PID` (objects are shared
safely by concurrent fetches; the ref is the entry's own and is deleted
right away) and reads its tree. Each held lock gains `key`, `TREE GATE`.
A lock whose key matches and that has no `exit` yet is joined: the entry
writes `$lock/clients/PID` with its own session pid, prints the attached
seat line, copies `run.log` from offset 0 as in D1 and, once `exit`
exists, exits with it. If the lock is gone between the match and the
registration, the entry claims as usual.

The owner keeps the lock after the run ends until every registered
attacher has removed its file, at most two poll intervals, so an attacher
always reads `exit`. The bundle is read before the busy check, so a claim
refused with 75 has still sent its bundle; the bundle of a lane is small
next to a gate's run, and the refusal of a full host now costs one more
transfer.

This is the pattern of `lagrange-prepush` for a sha already queued or
running (`deployment/FR-393`): `attached to SHORTSHA`, wait, exit as it
exits.

### D4. The run outlives a lost client for an orphan time

The owner's watchdog counts the clients of a run: its own session while it
lives, and each `clients/PID` whose entry lives and whose recorded session
lives. A run with no client for `LANE_GATE_ORPHAN_S` is stopped. 300 s by
default: a killed agent command that reruns the same tree, after the
offload's own 60 s local wait, finds the run still going and joins it, so
its work is not thrown away; the seat stays held at most 5 minutes for no
one. 0 stops at once.

The watchdog writes `$lock/orphaned` (epoch seconds) when it first sees no
client and removes it when a client attaches; the claim writes
`$lock/started` (epoch seconds, `date +%s`, which GNU and BSD share).
`reclaim` gains three rules for a live holder, so a holder whose watchdog
cannot act is freed too: `orphaned` older than the orphan time; no
`client` file and parent pid 1, which is every holder started before this
change; `started` older than the wall time plus the grace (D5).

A live holder is never cleaned from outside while it runs: its own
`cleanup` would later remove the lock path, which by then may be a new
claim's. `reclaim` sends it SIGTERM, which every version of the entry traps
into `cleanup` (stop the unit, restore the clone, remove the lock), and
waits for the lock to go, polling. Only a lock still there after
`LANE_GATE_GRACE_S` is cleaned by `reclaim` itself, after SIGKILL to the
holder, as a dead holder's is today. The claim waits on that one seat; the
others are tried first, so a claim never waits behind a stale seat while a
free one exists.

### D5. A wall time per gate kind

`systemd-run` gets `--property=RuntimeMaxSec=` of the wall time plus
`LANE_GATE_GRACE_S` (300), so systemd stops the unit even with no entry
alive. The watchdog stops the run at the wall time itself, first, so the
entry can print why and exit 124, the exit `testing/FR-1356` gives a hung
heavy run. Two values, because a prepush or a step runs inside
`mix gatehouse.heavy` and may wait in the host queue before its seat:

| Setting | Role default | Reason |
| --- | --- | --- |
| `LANE_GATE_MAX_S_PRECOMMIT` | 3600, until task 1.2 measures | the precommit is the cheap gate; a run past an hour holds one of two seats |
| `LANE_GATE_MAX_S_HEAVY` | 14400, until task 1.2 measures | over 2 x the 111 min prepush of 2026-11-17, plus queue wait |
| `LANE_GATE_ORPHAN_S` | 300 | D4 |
| `LANE_GATE_POLL_S` | 5 | a hangup frees a seat within seconds; a poll is one `ps` and a `wc` |
| `LANE_GATE_GRACE_S` | 300 | the time the entry's own stop has before systemd's |

Role variables: `lagrange_loop_lane_gate_max_seconds: {precommit:, heavy:}`
and `lagrange_loop_lane_gate_orphan_seconds`; the poll and the grace are
entry defaults, not role settings.

### D6. The client keeps its session alive

Both gatehouse clients add `-o ServerAliveInterval=15 -o
ServerAliveCountMax=4` to their `@ssh` options. A host that stops
answering then ends the call in about 60 s with ssh's exit 255, instead of
the workstation's TCP keepalive of hours. A run that printed the seat line
and then ends 255 is reported as a lost host, not as a red gate, and
records no pass (a pass is recorded only on exit 0 today; S2 of
`testing/FR-1405` keeps it so).

### D7. The last run log stays

At the end the owner moves `$lock/run.log` to
`$LANE_GATE_LOGS/lane-gate-REPO-N.last.log`, replacing the previous one.
This incident left nothing to read; the next long run leaves its output and
the line that ended it.

## Thresholds

- Hangup to seat free: `LANE_GATE_ORPHAN_S` + one poll, 305 s by default,
  when the session process exits; plus up to 10 minutes for a half-open
  connection (sshd's alive check). Bounded in every case by the wall time.
- Wall time: D5's table.
- Silent host to client exit: 15 s x 4 = 60 s.

## Prior Art

- `lagrange-prepush` (`deployment/FR-256`, `deployment/FR-393`): a run
  detached from its client, with a log and an exit file, and attach of a
  sha already running. D1 and D3 reuse its shape.
- `testing/FR-1356`: the heavy queue stops a run that printed nothing and
  used no CPU for `hang_minutes`, exit 124. D5 takes its exit. Its idle
  check was considered for the lane-gate precommit too; rejected for now
  because a precommit outside the heavy queue has no CPU sampler, and a
  wall time bounds a busy loop as well as a silent one.
- `systemd.exec(5)` `IgnoreSIGPIPE=` and `systemd.service(5)`
  `RuntimeMaxSec=`; `sshd_config(5)` `ClientAliveInterval`.

## Reuse Record

- `reclaim` and `cleanup` of `lagrange-lane-gate`: extended, not replaced;
  every stop goes through `cleanup`, so the clone is restored one way.
- `lagrange-prepush`'s attach and exit file (`deployment/FR-393`): the
  pattern for D3; not called, because its runs are branch runs in prepush
  clones, not bundled trees in lane-gate seats.
- `Gatehouse.HeavyRun.Queue` hang check (`testing/FR-1356`): exit code
  reused; the check itself not, see Prior Art.
- `Gatehouse.GateSlot.Offload` and `Gatehouse.HeavyRun.Remote`: their
  `@ssh` lists gain two options; their parsers of the seat line are reused
  unchanged, which is why the attached seat line keeps the prefix.
- `LagrangeHost.LoopHostCase` and the stubs of
  `loop_host_lane_gate_test.exs`: reused for the new test file; the stub
  `systemd-run` learns to record its pid so the stub `systemctl stop`
  kills it, and to honour `RuntimeMaxSec`.
- Searched and not reused: `Gatehouse.Gates` slot timeouts (local slots,
  not host seats), `lagrange-serve` (no client to watch).

## Enforcement

- `test/loop_host_lane_gate_hangup_test.exs` in lagrange_host, a local play
  with the stubs above, grades `deployment/FR-446` to `deployment/FR-448`;
  `test/gatehouse/lane_gate_keepalive_test.exs` in gatehouse grades
  `testing/FR-1405`. Both run in `mix precommit` of their packages.
- The existing tests of `deployment/FR-370` and `deployment/FR-422` run
  unchanged and must stay green: the change edits no existing test.
- On dev1, task 3.1 kills a real client mid-run and reads the seat free.

## Risks

- A pid recorded for the session is reused by another process while the
  entry still descends from it: impossible, since a descendant keeps its
  ancestor alive or is reparented away from it.
- The copier's poll adds up to `LANE_GATE_POLL_S` of latency to the
  streamed output; the transport seconds `Remote` records start at the
  seat line, which is printed by the entry itself, not the copier.
- Reading the bundle before the busy check sends a bundle that a full host
  then refuses. Accepted, D3.
- Holders started before the converge have no `client` and no `key`. They
  are freed by the parent-pid-1 rule of D4 and never matched for attach.
- Two claims of the same new tree at the same moment both find no running
  match and take two seats. The window is the bundle fetch; a lock on the
  probe step (`mkdir` of `lane-gate-REPO-claim.lock`) closes it and is in
  task 2.3.

## Open Questions

1. The wall-time defaults (D5) are not measured for the precommit.
   Options: (a) 3600 / 14400 now, adjusted by task 1.2; (b) no default,
   off until measured; (c) derive from the seat history at each start.
   Recommended: (a), so the next hung run is bounded from the first
   converge.
2. Does the heavy wall time count the wait in the host queue? Options:
   (a) yes, the unit's whole life, as written; (b) only from the heavy
   seat's admission, which needs `mix gatehouse.heavy` to report it.
   Recommended: (a) now; (b) only if a prepush is ever stopped while it
   waited.
3. Should the host's sshd alive check be shorter for the loop accounts
   (for example `Match User` with 30 x 4) so a half-open session frees its
   seat within 2 minutes instead of 10? Recommended: no, not in this
   change; it is a `deployment/FR-013` hardening setting, and the orphan
   time plus the wall time already bound the seat.
4. The orphan time 300 s (D4) holds a seat for up to 5 minutes for a client
   that never comes back. Options: 300, 60, 0. Recommended: 300, for the
   rerun of a killed agent command; revisit with task 3.1's reading of how
   soon reruns come.
