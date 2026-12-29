## Context

Two admissions start work on a machine. The loop admits a new coder turn
through `Lagrange.Loop.LoadAdmission.admit?/3` (`coding-loop/FR-412`): with
turns already running, it holds a new one while the one-minute load, net of
steal (`coding-loop/FR-523`), is over `load_per_core` (2.0) times the cores,
halved during a proof or an aged heavy run (`coding-loop/FR-413`,
`coding-loop/FR-605`). The orchestrator spawns local agents by its skill,
with no measurement at all.

Every gate is admitted against a different figure: the seat's ceiling of
1.5 per CPU (`testing/FR-1348`) compared with the five-minute load
(`testing/FR-1409`) through `Gatehouse.HeavyRun.Seat.over/2`. On dev1 that
is 24 against the loop's 32; on the Mac it is 21, and nothing holds an
agent. Work admitted over the ceiling keeps every gate closed: the audit
found the host at 35-43 and the Mac at 28-52.

## Goals / Non-Goals

**Goals:**

- A new coder turn and a new local agent wait while the machine is at the
  ceiling every gate is admitted against, on the same reading.
- One read-only check answers "may I start one more" for any caller.
- Running work is never stopped.

**Non-Goals:**

- Changing the ceiling, `slots:`, `load_per_core`, the halving or any
  memory bound (proposal, Non-Goals).
- Gate admission, which already uses the ceiling.

## Decisions

### D1: the ceiling is a second bound beside FR-412, not a replacement

Dropped with `coding-loop/FR-618` by `scr/001-a-turn-hold-on-check-load-contradicts-the-owners-rule.md`.

`admit?/3` keeps its own bound and gains one more test: after the FR-412
comparison admits, it calls `Gatehouse.HeavyRun.Seat.loads/0` and
`Seat.over/2` with `Seat.ceiling/1`, and holds with `waiting: load L over
ceiling C` when `over/2` names a reason. Both bounds must admit. A machine
with no running turn still starts one, as FR-412 says, so a loaded machine
never starves the loop.

Alternatives: lower `load_per_core` to 1.5 (rejected: it keeps the
one-minute figure, which `testing/FR-1409` chose against because it swings
with every test run, and it changes a setting the owner owns); replace the
FR-412 bound (rejected: it carries the proof and aged-run halving the seat
does not know).

### D2: the check is a `mix gatehouse.heavy` verb, read-only

`room` sits beside `seat` in `Mix.Tasks.Gatehouse.Heavy`, which already
prints the seat's reading (`seat [--json]`). It reuses `Seat.loads/0`,
`Seat.ceiling/1` and `Seat.over/2`, so it can never disagree with a gate's
admission. Exit 75 (`EX_TEMPFAIL`) means "try later", as the heavy queue's
refusals use. It takes no lock and writes nothing, so an orchestrator can
call it as often as it likes.

Alternatives: a lagrange_loop task (rejected: lanes and the RESHER
orchestrator do not run the loop; gatehouse is the shared dependency); a
hook that blocks the spawn tool (rejected: hooks are tooling the owner
gates, and a skill rule plus a check is enough for a first step).

### D3: the orchestrator's rule lives in the shipped skill, checked by a test

`lagrange-orchestrator` gains one rule beside its "sub-agent per local
item" line (`lagrange@a1dceb4587:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:141`):
check room before each spawn, hold on 75, ask again on a hand-back or after
ten minutes, never stop a running agent for load. A test reads the shipped
file and fails when the rule is missing or only inside a fenced block, as
`claude_plugin_orchestrator_handoff_test.exs` reads the shipped skill.

## Risks / Trade-offs

- [Fewer turns start on dev1 while it runs 10 slots] -> that is the point:
  the audit shows the extra turns only made every gate wait. The idle-machine
  clause keeps the loop moving.
- [The five-minute figure lags a falling load by minutes] -> a turn starts a
  few minutes late; the same lag already governs every gate.
- [An orchestrator ignores the rule] -> the check is advisory for agents;
  the measurement task (4.1) shows whether it is followed.

## Migration Plan

The loop gets the hold with its next pin; no converge. The skill ships with
the plugin's next version. Rollback is a revert; nothing is stored.

## Open Questions

1. **Why did the FR-412 bound of 32 not hold dev1 under 35-43?**
   Recommended: measure it in task 4.1 before any other change, reading
   the loop's hold lines beside the load. Candidates: turns admitted while
   the load was low and rising; steal subtracted from the figure; a host
   profile `load_per_core` override. The new bound holds either way.
2. **Should the room check also gate a local loop started under standing
   permission 14?** Recommended: yes, the same rule; the permission already
   asks for "load under its core count", and the ceiling is lower. The
   alternative is leaving the permission's own figure, which nothing
   measures.
3. **Should a held spawn be logged?** Recommended: no new log; the
   orchestrator's decision log row for a start already carries the load
   figures. The alternative is an event per hold, which adds a writer for
   no reader.

## Evidence

- Seat ceiling 1.5 per CPU: `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:17`.
- FR-412 bound and its one-minute reading:
  `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33-51`,
  `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:132` ("The
  machine's one-minute load").
- `load_per_core` 2.0: `packages/lagrange_loop/lib/lagrange/loop/config.ex:56`.
- dev1 slots 4 to 10 on 2026-11-19, load 35-43 on 16 cores since: the
  gate-limits audit of 2026-11-20.
- Mac load 28-52 on 14 cores: MEASURED 2026-11-17 and 2026-11-19 (audit);
  `uptime` at lane start 2026-11-20 read 8.49 / 23.43 (one / five minutes).
- Tests pass at load 20 and fail at 40-60: MEASURED 2026-11-06 and
  2026-11-17 (audit, rows of `docs/agents/measurements.md`).

### Reuse record

- `Gatehouse.HeavyRun.Seat.loads/0`, `ceiling/1`, `over/2`, `cpus/0`: reused
  unchanged by both admissions.
- `Lagrange.Loop.LoadAdmission.admit?/3`, its `hold/3` and `lift/1`: one
  more comparison.
- `Mix.Tasks.Gatehouse.Heavy`: one verb beside `seat`.
- The shipped-skill reading of `claude_plugin_orchestrator_handoff_test.exs`: reused for FR-619, with fenced blocks skipped.
- Considered and not used: `Gatehouse.HeavyRun.Bound` (bounds a holder's
  run time, not admission); `Lagrange.Loop.Health` (reports stalls, admits
  nothing).

## Forward review

### Related changes

- `admit-a-starved-heavy-run-within-a-bound` (depends on): owns the aged
  heavy run that halves the FR-412 bound; this change leaves that halving
  as is.
- `budget-each-loops-machine-share`: memory and disk shares; not touched.
- `partition-a-full-suite-by-its-seats-cores`: sizes a full suite to the
  seat's cores; reads the same seat, admits nothing new.

### Options

Lower `load_per_core`, replace FR-412, add a second bound (chosen), or a
spawn hook. D1 and D2 give the reasons.

### Load and time budget

One `/proc/loadavg` or `sysctl` read per admission, already done by
`Seat.loads/0`; under a millisecond.

### Complexity

One clause in `admit?/3`, one verb of about 40 lines, one skill line.

### Resource bounds

Nothing new is stored or held.

### Recursion and re-entry

None: the check reads, and the hold is re-evaluated on the loop's next tick.

### Failure and degraded mode

An unreadable load admits, as FR-412 and the seat already do, so a broken
reader cannot stop all work.

### Security and tenancy

No new input crosses a trust boundary; the verb reads the machine's own load.

### Public interface

`mix gatehouse.heavy room --running N [--json]`, exit 0 or 75; the hold text
`waiting: load L over ceiling C`.

### Observability

The loop's existing hold line names the ceiling; `room` prints both figures.

### Second and third step

If the measurement of 4.1 shows agents still started over the ceiling, a
second step can make the spawn hook enforce the check; that is the owner's
tooling decision.

### Grounding

Every figure above is cited in Evidence.
