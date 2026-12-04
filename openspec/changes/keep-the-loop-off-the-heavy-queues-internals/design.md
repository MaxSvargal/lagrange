## Context

The loop gates its tasks through the same heavy-run seat the person's
`mix prepush` uses, and reports the seat's queue on its state page. It was
built against the queue's files before `gatehouse` stated a surface for
them.

## Evidence (MEASURED 2026-11-24)

Read on `origin/main` at `526adf831`.

The loop's calls into internal heavy-run modules:

| Loop site | Call | Internal module |
|---|---|---|
| `packages/lagrange_loop/lib/lagrange/loop/gate.ex:313` | `Queue.dir/0` | `Gatehouse.HeavyRun.Queue` |
| `packages/lagrange_loop/lib/lagrange/loop/gate.ex:315` | `Tickets.locked/2` | `Gatehouse.HeavyRun.Queue.Tickets` |
| `packages/lagrange_loop/lib/lagrange/loop/gate.ex:316` | `Seat.record/4` | `Gatehouse.HeavyRun.Seat` |
| `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:136` | `Seat.history/0` | `Seat` |
| `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:137` | `Tickets.all/1`, `Queue.dir/0` | `Tickets`, `Queue` |
| `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:138` | `Seat.name/1` | `Seat` |
| `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:406` | `Seat.ticket_kind/1` | `Seat` |
| `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:167` | `Records.state_dir/0`, `Queue.aged/1` | `Records`, `Queue` |
| `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:248` | `Records.read/1` | `Gatehouse.HeavyRun.Records` |
| `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:23` | `Remote.seats/1`, `Remote.report/1` | `Gatehouse.HeavyRun.Remote` |
| `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:32` | `Route.decide/4` | `Gatehouse.HeavyRun.Route` |
| `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:39` | `Seat.report/1`, `Seat.duration/2`, `Seat.number/1` | `Seat` |

16 distinct functions of 6 internal modules from 5 loop files. Each of
those modules declares `@moduledoc tier: :internal`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:22`,
`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:11`,
`packages/gatehouse/lib/gatehouse/heavy_run/records.ex:8`,
`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:16`,
`packages/gatehouse/lib/gatehouse/heavy_run/route.ex:18`).

Two route assemblies: the queue builds its local report, the run kinds
queued ahead and the remote reports and calls `Route.decide/4`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:986-1003`, cached
through the process dictionary at `:962`); the loop builds a local report
with durations from passed gate runs, its own "ahead" and a fallback when
no seat knows a duration
(`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:21-70`).

Tickets are string-keyed maps: `queue.ex` reads 66 `ticket["..."]` keys,
35 distinct names across `heavy_run/`, and `packages/gatehouse/lib/gatehouse/heavy_run/` holds no `defstruct`.

Other internal modules used across packages (`git grep -w` counts of the
module name): `Gatehouse.Base` (`packages/gatehouse/lib/gatehouse/base.ex:19`)
19 in `gatehouse_openspec/lib`, 6 in `lagrange_loop/lib`, 4 in `ops/lib`;
`Gatehouse.Actor` (`packages/gatehouse/lib/gatehouse/actor.ex:9`) 13, 2 and
2. Not in scope (proposal.md, Non-Goals).

`admit-every-gate-run-through-one-seat` design.md, Public interface, lists
`mix gatehouse.door`, the `gatehouse_seat` archive, `seat: [targets:]` and
the removed variables; no Elixir function.

## Decisions

### D1. The public interface

```elixir
defmodule Gatehouse.HeavyRun do
  @moduledoc tier: :public

  @type view :: %{tickets: [map()], history: [map()], host: String.t()}

  @spec record_run(String.t(), number(), integer()) :: :ok
  @spec view(Path.t()) :: view()
  @spec aged(Path.t() | nil) :: map() | nil
  @spec proof_holder() :: map() | nil
  @spec ticket_kind(map()) :: String.t()
end
```

- `record_run(kind, seconds, status)` is the body of `packages/lagrange_loop/lib/lagrange/loop/gate.ex:313-317`:
  `Tickets.locked(Queue.dir(), fn -> Seat.record(kind, seconds, status, nil) end)`.
- `view(root)` returns `%{tickets: Tickets.all(Queue.dir()), history:
  Seat.history(), host: Seat.name(root)}`; `StateReporter` keeps its
  `:seat`, `:tickets` and `:host` options for its tests and defaults them
  from `view/1`.
- `aged(state_dir)` is `Queue.aged(state_dir || Records.state_dir())`.
- `proof_holder/0` is `Records.read(port())`.
- `ticket_kind/1` delegates to `Seat.ticket_kind/1`.

The view stays a map of today's maps on purpose: the seat change rewrites
tickets, and the loop already reads these keys.

### D2. Enforcement

`.gatehouse.exs` `package_surface:` already reports a package's use of an
internal module of another (`platform/FR-040`). The loop's rows for
`Queue`, `Queue.Tickets` and `Records` go; `Seat`, `Remote` and `Route`
keep one row each for `gate/route.ex`, with the reason "the one router of
`gates/FR-060` takes it". If the check holds these as baseline rows, the
rows shrink in `surface.baseline` by `--write`.

### D3. How this meets the seat change

The seat change's tasks 3.1 (one queue) and 5.1 (deletions) delete or
reshape `Tickets`, `Records` and the port seats. After this change they
reimplement the five functions of D1 over the new seat, and the loop is
untouched. When the seat change is next edited, its design gains one line
naming D1 as part of its public interface; this draft does not edit it.

## Risks / Trade-offs

- `record_run/3` moves a lock acquisition across a package boundary; the
  lock path and order are unchanged (`Queue.dir/0` then `Tickets.locked/2`).
- `view/1` reads all three sources even when a test option replaces one;
  `StateReporter` evaluates its option defaults lazily today, and keeps a
  lazy default per key.

## Reuse record

Today's internal functions, unchanged; the existing package-surface check.
