## Context

The watch grew one concern at a time; each approved change added its
pass beside the others. The runner's split
(`split-the-runner-by-responsibility`) set the pattern this change
follows: move without changing, delegates on the old module, no test
edits.

## Evidence (MEASURED 2026-11-24)

Read on `main` at `526adf831` with `wc -l`, `git grep` and `git log`.

| Section of `packages/lagrange_loop/lib/lagrange/loop/watch.ex` | Lines | Target |
|---|---|---|
| moduledoc, `tick/...`, `ticked/...` (`:74` to `:265`) | about 190 | `Watch` |
| `gate_spend/2`, `prompt_adherence/2` (`:266` to `:388`) | about 120 | `Watch.Daily` |
| `decide/2`, `rank/1` and helpers (`:389` to `:884`, but `in_flight/2`, `run_units/0` and `approved/1`) | about 460 | `Watch.StartRule` |
| `approved/1` (`:616` to `:625`) | about 10 | `Watch.Base` |
| `summary/1` (`:885` to `:909`) | about 25 | `Watch` |
| `read/2`, `view/3`, claims (`:910` to `:996`) | about 85 | `Watch.Base` |
| `live/...`, `slots/...` and their helpers (`:997` to `:1112`) | about 115 | `Watch` |
| ended, orphaned, stalled, person-red and unit-failure passes (`:1113` to `:1598`) | about 485 | `Watch.Ended` |
| unit helpers (`:1599` to `:1678`, `:1799` to `:1860`) | about 140 | `Lagrange.Loop.Units` (prior change) |
| `watching?/1`, `paused/1` (`:1679` to `:1703`) | about 25 | `Watch` |
| `launch/...`, deliveries, `answer_orphan/2` (`:1704` to `:1945`, less the unit helpers) | about 180 | `Watch.Launch` |
| `run_started/3`, `crashed/...`, the process (`:1946` to `:2054`) | about 110 | `Watch` |

- Open changes citing `watch.ex`: 48 (46 approved, 2 draft), by
  `git grep -l 'watch\.ex' openspec/changes`.
- Commits touching it on `main` from 2026-10-25 to 2026-11-24: 79.
- The start rule section calls one system command, the unit listing of
  `in_flight/2` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:559`),
  which the tick calls (`:134`) and hands to `decide/2` as
  `ctx.in_flight`. It stays with the tick, so `StartRule` is pure.
- Tests: 14 `watch_*_test.exs` files and `simulation_test.exs` under
  `packages/lagrange_loop/test/lagrange/loop/`.

## Decisions

### D1. The interface

```elixir
defmodule Lagrange.Loop.Watch.StartRule do
  @spec decide([Watch.row()], map()) :: map()
  @spec rank([map()]) :: [map()]
  @spec order(map()) :: term()          # the sort key of today's order/1
end

defmodule Lagrange.Loop.Watch.Daily do
  @spec gate_spend(Path.t(), DateTime.t()) :: :recorded | :done
  @spec prompt_adherence(Path.t(), DateTime.t()) :: :asked | :met | :done
end

defmodule Lagrange.Loop.Watch.Base do
  @spec read(Path.t(), keyword()) :: [Watch.row()]
  @spec view(Path.t(), String.t(), keyword()) :: Path.t()
  @spec approved(Path.t()) :: [String.t()]
end

defmodule Lagrange.Loop.Watch.Ended  # one entry per pass the tick calls today
defmodule Lagrange.Loop.Watch.Launch # launch/7 and the delivery start, as today
```

Return types are the ones the current functions have; the split writes
each `@spec` from the code and changes none. Each new module is
`@moduledoc tier: :internal`. `Watch` keeps `defdelegate` for
`decide/2`, `rank/1`, `approved/1`, `gate_spend/2`,
`prompt_adherence/2`, `read/2` and `view/3`. `summary/1` stays on
`Watch`.

### D2. One direction

`Watch` calls the five modules; none of them aliases `Watch`. A shared
private helper (the `@unit` prefix, `path/1`) moves to the module that
uses it most and is called from there.

## Risks

- A module attribute used by two sections (`@unit`, `@answer_unit`,
  `@restart`, `@passed`) must keep one definition. Task 1.3 greps for
  each in the new files.
