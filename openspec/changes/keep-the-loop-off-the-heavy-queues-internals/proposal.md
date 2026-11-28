## Why

`lagrange_loop` reads and writes the heavy-run queue through six modules
that `gatehouse` marks `@moduledoc tier: :internal` (MEASURED 2026-11-24 on
`526adf831`): `Gatehouse.HeavyRun.Queue`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:22`), `Queue.Tickets`,
`Seat` (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:11`), `Records`
(`packages/gatehouse/lib/gatehouse/heavy_run/records.ex:8`), `Remote` and
`Route`. Five loop files make 16 distinct calls into them:

- `packages/lagrange_loop/lib/lagrange/loop/gate.ex:313` takes the queue
  directory, takes the queue's file lock and writes a seat duration row
  itself, so the loop knows the queue's lock protocol.
- `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:136` reads the
  seat history, every ticket file and the seat name, and `:340` derives a
  ticket's kind, reading the ticket's string-keyed JSON map.
- `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:167` reads the
  aged publication and `:249` the proof seat's record file.
- `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:23` assembles a
  local report, the queue ahead and remote reports and calls
  `Route.decide/4`, as the queue itself does at
  `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:986`, with a fallback
  rule only the loop applies.

`admit-every-gate-run-through-one-seat` (approved, 0 of 8 tasks) replaces
the queue, the seat records and the router (`gates/FR-056` to `FR-060`) and
states its public interface as commands only (its design.md, Public
interface). It does not name the Elixir calls the loop makes, so as written
it must rewrite five loop files it does not list, or keep six internal
modules' function shapes alive for them. This change names those calls
once on the public side before that change starts, so the seat change
swaps one module's body and the loop does not move again.

## What Changes

- **`Gatehouse.HeavyRun` states what the loop may call** (`gates/FR-080`):
  `record_run/3`, `view/1`, `aged/1`, `proof_holder/0` and `ticket_kind/1`,
  tier `:public`, each a body moved from the loop call site or a delegate
  to today's internal function.
- **The loop calls only those** for recording, reporting and admission.
  `Lagrange.Loop.Gate.Route` keeps its calls into `Remote`, `Seat` and
  `Route` and is listed as the one remaining reach: the one router of
  `gates/FR-060` takes it.
- **A boundary row says so.** The loop's references to
  `Gatehouse.HeavyRun.Queue`, `Queue.Tickets` and `Records` are refused by
  the package-surface check outside `gate/route.ex`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the heavy-run calls another package may make (`gates/FR-080`).

## Impact

- `gatehouse`: `heavy_run.ex` gains five public functions; `api.snapshot`.
- `lagrange_loop`: `gate.ex`, `state_reporter.ex`, `host_profile.ex`; no
  behaviour, event, log line or option changes.
- `admit-every-gate-run-through-one-seat`: its task 3.1 and 5.1 reimplement
  these five functions instead of editing the loop.

## Non-Goals

- The router: `gates/FR-060` makes one router; the loop's fallback rule
  is a decision for that change.
- Ticket structs. The seat change rewrites the ticket; a struct now would
  be rewritten with it.
- `Gatehouse.Base` and `Gatehouse.Actor`, also internal and used across
  packages; their tier is a separate decision (design.md, Evidence).

## Consumers

- `lagrange_loop` is the caller today; `lagrange_host`'s scenario and
  rehearsal turns already use `Gatehouse.HeavyRun` and are unchanged.
  Cost: five functions and three loop files.
  Escape hatch: none needed; nothing a product configures changes.
