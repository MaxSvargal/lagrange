## Context

A lane's gate can run on the loop host in two ways. The remote seat
(`testing/FR-1347`, `Gatehouse.HeavyRun.Remote`) sends a bundle with `ssh
HOST lagrange-lane-gate REPO GATE` for a prepush or a `step:NAME`; the
precommit offload (`testing/FR-1247`, `Gatehouse.GateSlot.Offload`) does
the same for a precommit. Both read the port until `ssh` exits. The host's
entry takes a lane-gate seat, prints its seat line, and runs the gate in a
systemd unit; inside the unit a heavy gate waits in the host's heavy queue
for a heavy seat.

`end-a-lane-gate-run-when-its-client-hangs-up` gave the host three ends: a
run whose client is gone stops after the orphan time (`deployment/FR-446`),
a run at its wall time stops with exit 124 (`deployment/FR-448`), and every
client sets `ServerAliveInterval=15` and `ServerAliveCountMax=4`
(`testing/FR-1405`), so a host that stops answering ends the call. None of
them ends a wait on a host that answers: the keep-alive keeps the session
open, and the wall time of a step is the prepush's 14400 s.

The overload rerun (`testing/FR-1349`) runs a red step again on a seat
under its ceiling through `Remote.run/2` with the group leader pointed at a
`StringIO`; the output is printed only after the rerun ends.

`Gatehouse.Catches.step_red/4` writes the `step_red` event of
`testing/FR-1238`. Events hold no free text (`verification/FR-1128`, in
`record-agent-work-in-one-event-shape`, 12 of 15 tasks), so no message
reaches the event file.

## Goals / Non-Goals

**Goals:**

- No client waits on a host longer than the host's own limit for that kind
  of run, plus a fixed margin.
- A step's host run is bounded by a step's measure, not a prepush's.
- An operator sees an overload rerun progress while it waits.
- Every red step can be explained after the fact from local files.

**Non-Goals:**

- The heavy queue's own wait bound, starvation admission and seat shape
  (`testing/FR-1408`, `gates/FR-056`, `gates/FR-057`).
- Which steps an overload reruns, and its seat wait (`testing/FR-1378`,
  `testing/FR-1379`).
- Changing any load ceiling, seat count, hold bound or quarantine row.

## Decisions

### D1: the client deadline is the host's wall time for the kind plus its grace plus 60 s

`Remote.listen/5` and `Offload.listen/4` take a deadline in monotonic
milliseconds and arm one `Process.send_after/3` timer; the `receive` gains a
clause for it. At the timer the client calls `Port.close/1` (which ends the
`sh` that `exec`ed `ssh`), prints the deadline line with the last non-blank
line it read, and returns `{:deadline, seconds}`; both callers map it to
exit 124 and record no pass, as a lost host does under `testing/FR-1405/S2`.

- The default per kind (1800 s, 3600 s, 14400 s) is the host's own wall
  time (`deployment/FR-513`, `deployment/FR-448` defaults), plus 300 s,
  the host's `LANE_GATE_GRACE_S` default, plus 60 s for transport. The
  host normally ends the run first with its own 124; the client deadline
  is the backstop for a host whose entry or unit did not.
- The deadline counts from the `ssh` start, not from the seat line, so a
  wait for a lane-gate seat is bounded too.
- Output does not extend it: P1's host printed `queued` and then nothing,
  and a host printing progress forever is the same fault.
- Enforcement: `testing/FR-1430/S1` runs a stub that never exits; with no
  deadline it hangs and the test's own timeout fails it.

Rejected: an idle timeout (no output for N s). Steps print nothing while
they work (`package_surface` prints one line at its end), so an idle bound
short enough to matter would stop green runs. Rejected: reading the wall
times from the host. A host that hangs is the case the deadline exists
for; the client needs its own figure.

### D2: the step wall time is 1800 s, about four times the slowest step

`LANE_GATE_MAX_S_STEP` defaults to 1800 s. The slowest step measured on
dev1 ran 474 s (`tree_guards`); the others ran 56-394 s, and
`package_surface` 19-55 s. The host wall time counts from the unit's
start, so it includes the heavy-queue wait inside the unit; 1800 s lets a
step wait up to about 22 min for a seat and still finish, and ends the
78-min and 48-min waits of P1 at 30 min with a line that names them. The
precommit (3600 s) and prepush (14400 s) wall times are unchanged.

Rejected: a lower bound such as 600 s. With two 2-hour prepushes holding
both seats, a 600 s step would fail on most busy afternoons, which turns a
slow green into a red; 1800 s, combined with `testing/FR-1408`'s admission
at twice `starve_after_s` (also 1800 s), is the point where a wait means a
fault. The value is a default in the role, so a host can set it.

### D3: the overload rerun prints through a line-forwarding group leader

`Gatehouse.Gates.Overload.run/3` replaces the `StringIO` with a small
process that, for each `put_chars` request, appends the text to its buffer
and writes each completed line, prefixed with `rerun SEAT: `, to the
original group leader. At the end it returns the buffer as the rerun's
output. Enforcement: `testing/FR-1431/S1` asserts the first line is
printed before the stub prints its second.

Rejected: passing a callback through `Remote.run/2`. It would add an
option to a public function for one caller; the group leader keeps
`Remote` unchanged.

### D4: the reason is a signature in the event and a line in a side file

`step_red/4` adds `signature` and `class` to the event. `signature` is the
same normalised-first-line hash `verification/FR-1128` prescribes for a
finding (digits and hex runs folded, absolute paths made relative,
whitespace collapsed, SHA-256 cut to 16 hex). `class` comes from the
result: `:environment` and its kinds map to `environment` (`overload` for
`kind: :overload`), a message starting with a `path:line:` to `finding`, an
ExUnit summary to `test`, exit 124 to `timeout`, the line of
`testing/FR-1430` to `deadline`, the rest to `other`.

The text goes to `gatehouse/red-reasons.tsv` in the common git directory,
`signature<TAB>first line`, appended only when the signature is new, read
by `mix gatehouse.events reds`. It is not an event, so `verification/FR-1128`
holds; `compact` does not touch it. Its size is bounded by distinct
reasons: 599 reds on the Mac would write at most 599 rows of 300 bytes.

Rejected: putting the line in the event. It breaks `verification/FR-1128`.
Rejected: the catch ledger. It records a catch per fix
(`count-a-gate-catch-once-per-fix`), not every red.

## Risks / Trade-offs

- [A slow but healthy step on a loaded host now fails at 30 min where it
  waited up to 4 h] - Mitigation: the line names the wall time and the
  step; a host sets `step:` higher in its row; the heavy queue's own
  admission work (`testing/FR-1408`) shortens the wait that causes it.
- [A deadline the client hits while the host is still running leaves the
  host run going for the orphan time] - Accepted: `deployment/FR-446` stops
  it 300 s after the hang-up, and a rerun of the same tree inside that time
  joins it (`deployment/FR-447`).
- [A reason line could carry a secret from a step's message] - Mitigation:
  only the first line, cut to 300 bytes, in a file under the git directory
  that is never pushed; the same line already appears in the gate's log.

## Migration Plan

No data migration. Old `step_red` events stay and are listed with `no
reason recorded`. The step wall time reaches dev1 with its next converge
(task 4.1).

## Open Questions

- Should the client deadline also apply when a lane runs a heavy run on its
  own machine's queue? Recommended: no. A local run is bounded by the hold
  bound of `name-every-heavy-seat-holder-and-bound-its-hold` and, for its
  wait, by `testing/FR-1408`; this change bounds the host path only.
- 1800 s or 2400 s for the step wall time? Recommended: 1800 s (D2), from
  the audit's four times the slowest step run of 474 s; revisit with the
  measurement of task 4.2.
- Should a deadline give-up retry once locally, as a refused offload does?
  Recommended: no. A give-up after up to an hour is a fault to see, not to
  hide behind a second hour; the lane decides.
- Keep the reasons file forever or age it with `compact`? Recommended: keep
  it; it grows only with distinct reasons, and a later change can age it if
  task 4.2 shows it past 1 MB.

## Evidence

From the gate-limits audit of 2026-11-20 (read-only, `origin/main`
73c149197, the dev1 journal and gate logs, the Mac's event file):

- Row 1: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:234-282`, no
  client deadline; unit `lagrange-lane-gate-lagrange-1` queued 10:08:50 MSK,
  cancelled 11:32 (5250 s), for a 19-55 s step.
- Row 2: `packages/gatehouse/priv/mix/gate_slot.exs` Offload `listen/4`, no
  deadline (`@wait_s 60` covers only the local slot wait); hangs of 78 and
  48 min.
- Row 4: prepushes da8378ec (108 min) and db2ff6c3 (122 min) held both
  host seats.
- Row 5: `LANE_GATE_MAX_S_HEAVY=14400` for steps and prepushes; steps run
  19-474 s; green prepush walls 2-83 min, median 39 (MEASURED 2026-11-20).
- Row 3: step queue waits on dev1: `package_surface` 10793 s, `tree_guards`
  10428 s, `source_rules` 21855 s, `loop.rehearsal` 8348 s; they run in
  56/474/197/394 s.
- Row 12: `packages/gatehouse/lib/gatehouse/gates/overload.ex:246-265`
  prints into a `StringIO`; P1's unit log stopped at "queued".
- Row 32: 599 `step_red` events in the Mac's `.git/gatehouse/events.jsonl`,
  none with a reason; 166 of them `source_rules`.

### Reuse record

- `Gatehouse.HeavyRun.Remote.listen/5` and `Gatehouse.GateSlot.Offload`
  `listen/4`: extended with one timer clause each; their refusal and
  lost-host paths (`testing/FR-1405`) are reused for "no pass".
- The lane-gate entry's wall-time stop of `deployment/FR-448` (stop,
  restore, release, 124, `RuntimeMaxSec`, overdue-seat claim): reused with
  a third figure.
- `lane-gate.env.j2` and `lagrange_loop_lane_gate_max_seconds`: one key
  more.
- `Gatehouse.Gates.Overload.run/3`: its capture is kept, its sink changes.
- `Gatehouse.Catches.step_red/4`, `Gatehouse.Events.append/4`, `Events.key/1`
  and the finding signature of `verification/FR-1128`: reused; one side file.
- `Mix.Tasks.Gatehouse.Events`: one verb more.
- Considered and not used: `Gatehouse.HeavyRun.Bound` (bounds a holder, not
  a client), `Gatehouse.Catches` ledger (per fix, not per red).

## Forward review

### Related changes

- `end-a-lane-gate-run-when-its-client-hangs-up` (approved, 9 of 13): the
  host ends, which this change's client deadline triggers by hanging up and
  whose wall-time code it extends.
- `admit-a-starved-heavy-run-within-a-bound` (approved, 9 of 10): the
  queue-side bound; complementary.
- `admit-every-gate-run-through-one-seat` (approved, 0 of 8): the one queue
  and its routing; when it lands, `testing/FR-1430` applies to its host
  targets as they keep the `ssh` client.
- `rerun-only-load-sensitive-steps-on-overload` (approved, 0 of 5): fewer
  reruns; this change makes the remaining ones visible.
- `record-agent-work-in-one-event-shape` (approved, 12 of 15): the no-text
  rule this change keeps.

### Options

Two-way door. Every limit is an env value or a role default a host can
change; the event fields are additive.

### Load and time budget

No new process except one group-leader process per overload rerun. One
timer per remote run. One file append per new red signature.

### Complexity

Constant per line read and per red.

### Resource bounds

The reasons file grows by at most one 300-byte row per distinct red line.

### Recursion and re-entry

None. The deadline closes a port; it starts nothing.

### Failure and degraded mode

A failed append to the reasons file is ignored, as a failed event append is
today (`step_red/4` returns the error and the gate goes on). A port that is
already closed when the timer fires is a no-op.

### Security and tenancy

No secret is read. The reason line stays in the local git directory.

### Public interface

New env `GATEHOUSE_REMOTE_DEADLINE_S`; new role key
`lagrange_loop_lane_gate_max_seconds.step`; new env `LANE_GATE_MAX_S_STEP`;
new event fields `signature` and `class`; new verb `mix gatehouse.events
reds`.

### Observability

The deadline line, the step wall-time line, the `rerun SEAT:` lines and the
reds listing.

### Second and third step

Second: once `gates/FR-060` routes every run through the one queue, read the
per-kind deadlines from its target declaration. Third: feed `class` counts
into the watch's daily gate report (`coding-loop/FR-527`).

### Grounding

Read on `server/main` 73c149197: `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`,
`packages/gatehouse/priv/mix/gate_slot.exs` (Offload),
`packages/gatehouse/lib/gatehouse/gates/overload.ex`,
`packages/gatehouse/lib/gatehouse/catches.ex`,
`packages/gatehouse/lib/gatehouse/events.ex`,
`packages/gatehouse/lib/mix/tasks/gatehouse.events.ex`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`.
