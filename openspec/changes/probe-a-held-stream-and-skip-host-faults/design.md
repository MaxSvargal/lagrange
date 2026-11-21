## Context

See proposal.md, Why. The code as of `bb645fdc5`, and what the approved
change `hold-work-only-for-its-own-cause-and-say-so` (here "the approved
change") adds before this one starts:

- `Lagrange.Loop.StreamCost.check/3` skips every stream that already has
  an active `stream:` hold, so a hold is never read again. `judge/3`
  counts `kind != "closed"` over the last `cost_window` events of kinds
  `closed`, `verdict` and `harness_fault`. `place/3` writes
  `lifts: "resume --stream NAME"`, and only `resume/3` lifts.
- `Lagrange.Loop.Runner.record/5` writes a `harness_fault` with a
  `reason` text only. The sources a host causes are visible in that text
  or beside it: `restore_kept/4` returns `restore <ref>: <reason>[;
  uncommitted changes in ...]`; a gate check that ends on the machine
  carries `environment:` (`Lagrange.Loop.Gate` kinds `disk`, `read_only`,
  `docker`, `heavy_run`, `unreachable`, `unknown`), and `judge/8` parks it
  with `%{"environment" => kind}` on the `verdict` event; `heavy_run`
  exits the loop with 75 after a `wait_ran_out` event.
- `Lagrange.Loop.VerdictClass` classifies each red or lost row of the host
  verdict stream as `env`, `load`, `lost` or `code`
  (`coding-loop/FR-354`).
- `Lagrange.Loop.Refusals.backoff/1` doubles 15 minutes per identical
  refusal up to 4 hours.
- The approved change adds `cause` to park events (`coding-loop/FR-442`,
  with harness faults always `task`), filters the window by cause, adds
  `breaker:<change>`, the `Hold` column `expires_at`, `HoldLift.due/2`
  (lifts a hold at its expiry), `Holds.place/2` and `lift/3` with inbox
  items and verdict stream rows (`coding-loop/FR-445`), and the
  `breaker_half_open` re-trip with a 6 hour hold doubling to 48 hours
  (its D8).

## Goals / Non-Goals

Goals: a held stream learns by itself, at the cost of one task per
cool-off, whether it still fails; a host fault never holds a stream; the
orchestrator reads why a stream is held and when it is tried next without
opening the log. Non-goals are in proposal.md.

## Decisions

### D1. The probe replaces the expiry lift for breaker holds

For a `stream:` or `breaker:` hold, `expires_at` becomes the next probe
time. `HoldLift.due/2` skips breaker targets; `StreamCost` owns them. At a
tick past `expires_at` with no live probe, the watch picks the first
change of the hold that it would otherwise start (its usual order, every
other wait still applied) and starts it as a probe. When no change of the
hold is startable, nothing starts and the probe stays due; the status line
says `probe due, nothing startable`.

Alternatives: the approved change's expiry lift (D8), which opens the
whole stream at once. A stream of eight changes then runs up to eight
loops, each a batch of tasks, to learn one fact, and the re-trip waits for
the first own park of any of them. Rejected: one task gives the same fact
at the cost of one task run.

### D2. A probe is a code loop of one task run

The probe start carries `probe: <hold id>`. The runner forces a batch of
one task and ends the loop after its first task run ends. The outcome is
read from that task run's end event: `closed` is `converged`; a `verdict`
or `harness_fault` with cause `host` is `host`; any other end is
`parked`; a loop that ended with no task run end (refused start, kill,
crash) is `none`. The watch writes `breaker_probe` at the start and
`breaker_probe_end` when it reads the end, each with the hold, change,
task, outcome, cool-off and next probe time; the cool-off of the next
probe is read from the newest `breaker_probe_end` of the hold, so a
restart of the watch keeps it (FR-498/S5). A live probe is a loop row in
state running whose start names the hold.

Alternative: a separate probe runner. Rejected: the code loop already
gates, keeps and parks a task the same way, and a probe must judge the
task as a normal run would.

### D3. Cool-off 2 hours, doubled to at most 48 hours

`breaker_hold` defaults to 2 hours and `breaker_hold_max` to 48 hours,
both in `Lagrange.Loop.Config`. The doubling uses the formula of
`Refusals.backoff/1`, extracted to take the first wait and the cap; this
is its second user. A host or `none` outcome keeps the cool-off: the
stream did not fail.

Rationale: the night of 2026-11-16 the host faults cleared within hours,
and the loop sat idle until a person resumed it. A 2 hour first probe
costs one task run; a stream that truly fails reaches the cap after five
failed probes (2, 4, 8, 16, 32, then 48 hours) and then costs one task
every two days. The first wait supersedes the approved change's D8
(6 hours); the cap keeps D8's 48 hours, which the owner decided on
2026-11-14. Decided 2026-11-16 under standing permission 13.

### D4. Host attribution is one pure rule of the platform's evidence

A new `Lagrange.Loop.HostFault.classify(kind, data, verdicts)` returns
`{"host", class, fault}` or `nil`. `Runner.record/5` calls it for
`verdict` and `harness_fault` events and writes `cause`, `class` and
`fault`; `StreamCost` calls it at read time for an event with no `cause`.
The sources:

| Evidence | Class |
|---|---|
| `environment: heavy_run` on the check or the event | `load` |
| any other `environment` kind | `env` |
| a gate or preflight exit 75 | `env` |
| a harness fault from `restore_kept/4` (`restore <ref>: ...`) | `env` |
| a foreign red that stood after a rebuild on a green base, or a rebuild that failed (`coding-loop/FR-629`) | `env` |
| the heavy queue lost the task's run (`lost` row of its run) | `lost` |
| a `classified` row of the task's host verdict run with class `env`, `load` or `lost` | that class |

A turn error of the agent CLI stays `task`: it is the most common harness
fault, and its text is the agent's, which cannot prove a host fault (a
disk-full message from a test the task wrote reads the same). The host
verdict row is matched by the run id the gate record names, not by text.

Alternatives: let the agent claim `blocked_on: host` (rejected: the agent
grades itself, which `coding-loop/FR-442` exists to prevent); a separate
ceiling for host faults (rejected: a host fault already has its own
reaction, the env hold and the verdict reaction of `coding-loop/FR-355`).

### D5. A loop hold is reread on every tick and lifted when it no longer breaches

`StreamCost.check/3` no longer skips a held stream: for each active
breaker hold with `by: loop` it reruns `judge/3` over the window since
the last lift, and lifts with `lifted_by: loop` through `Holds.lift/3`
when it returns `nil`. It never re-places a held stream with a new
reason, so the reread writes nothing for a hold that still breaches. This
is what lifts the 2026-11-16 holds at the first tick after the upgrade,
when their breach came from host faults. Holds by a person or the
orchestrator are not breaker holds and are not read.

### D6. One view of a breaker hold, printed in three places

`StreamCost.view(root, now)` returns, per active breaker hold, the share
or median, its ceiling, the three newest own parks of the window (reason,
change, task, time), the count of host events left out, and the next
probe time with the cool-off or the live probe. `Status` prints it as the
FR-445 hold line followed by these fields, `Status.json/2` carries it as
an object under `holds`, and `Orchestrator.brief/2` prints the same line
in its `holds and budget` part. Reasons are cut to 120 bytes (117 and
`...`) so the brief's `brief_bytes` cap holds three per stream.

### Enforcement

The scenarios of FR-031, FR-442 and FR-498 to FR-500 are graded by the
tests the contract names. A test greps `packages/lagrange_loop/lib` for a
literal `"host"` cause and expects it only in `host_fault.ex`, so no
other path sets the cause.

## Reuse record

- `Lagrange.Loop.VerdictClass`: adopted for the class names and for the
  `classified` rows a host verdict run already has.
- `Lagrange.Loop.Gate` environment kinds: adopted as the evidence of a
  host gate failure.
- `Lagrange.Loop.Refusals.backoff/1`: its formula is extracted to take a
  first wait and a cap, and used for the cool-off (D3).
- `Lagrange.Loop.Store.Hold` `expires_at` and `HoldLift.due/2` (approved
  change): adopted for the next probe time; `due/2` skips breaker targets.
- `Lagrange.Loop.Holds.place/2` and `lift/3` (approved change): adopted
  for the probe lift and the reread lift, so both open and close the
  FR-445 item and rows.
- `Lagrange.Loop.Watch` start path and `Lagrange.Loop.Runner` batching:
  adopted for the probe run (D2).
- `Lagrange.Loop.PriorityHold.lines/1` and `Orchestrator.holds/1`:
  extended with the view of D6.
- `Lagrange.Loop.Spend.held/3`: considered, not adopted; the change spend
  hold has its own lift and is out of scope.
- `Lagrange.Loop.Steward`: considered, not adopted; the probe is a fixed
  rule of the breaker, not a policy decision.

## Risks / Trade-offs

- [A task fault that looks like a host fault, such as a test that fills
  the disk] → it still parks and still gets the env hold or the verdict
  reaction; FR-500 shows the count of host faults left out, so a stream
  whose count grows is seen.
- [A probe converges on an easy task while a hard one still fails] → the
  window starts afresh and re-trips after `cost_window` runs; the cost is
  bounded by the window.
- [The approved change lands with its D8 first] → this change's task 2.1
  replaces the expiry lift for breaker targets; nothing else of D8 stays.
- [A probe loop is killed again and again] → outcome `none` keeps the
  cool-off, and the watch's crash and OOM handling applies to it as to
  any loop.
- [The reread lifts a hold whose own parks were real but fell out of the
  window] → it can only lift when the window under the same ceiling does
  not breach, which is the rule a fresh hold is placed by.

## Migration Plan

No schema change beyond the approved change's `expires_at`. An active
breaker hold with no `expires_at` gets `placed + breaker_hold` at the
first tick that reads it, so a hold older than 2 hours is probed or
reread at once. Rollback: the old code ignores `cause: host`, `class`,
`fault` and the probe events, and the holds stay until resumed.

## Evidence

MEASURED 2026-11-16 on loop host dev1 (orchestrator's report): 26 changes
held by the breaker; the Lagrange streams `gates` 0.4, `loop` 0.6 and
`runtime` 0.6, the RESHER streams `core` 1.0 and `V` 1.0; many of the
parks were the night's host faults (a staging prepush with no browser,
dirty worktrees, a lost heavy queue); only `resume --stream` lifted.
MEASURED 2026-11-16 in this repository at `bb645fdc5`: the code facts in
Context. Records: `docs/agents/measurements.md`. Task 4.1 adds the count
of held changes before and after on staging.

## Open Questions

- How many of the 26 holds are host-only, and which harness fault texts
  stand behind them, is measured by task 4.1; it does not change the
  rule, only how many holds the first tick lifts.
