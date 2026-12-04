## Context

The loop runs each loop, answer and staging grade in a transient
systemd user unit and reads their state back. The code for that grew
inside `Lagrange.Loop.Watch` and was copied where another module needed
a piece of it.

## Evidence (MEASURED 2026-11-24)

Read on `main` at `526adf831` with `git grep` and `wc -l`.

| What | Where | Count |
|---|---|---|
| `systemctl` lookups | `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1801`, `packages/lagrange_loop/lib/lagrange/loop/stop.ex:168`, `packages/lagrange_loop/lib/lagrange/loop/limits.ex:67`, `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:266`, `packages/lagrange_loop/lib/lagrange/loop/gc.ex:402` | 5 sites, 4 styles |
| `kill -0` probes | `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1664`, `packages/lagrange_loop/lib/lagrange/loop/gc.ex:415`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:495`, `packages/lagrange_loop/lib/lagrange/loop/mcp.ex:225` | 4 |
| owner liveness rules | `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1658` (4 states), `packages/lagrange_loop/lib/lagrange/loop/gc.ex:401` (`active` only) | 2 rules |
| unit code in the watch | `systemd/3`, `alive?/2`, `active?/2`, `unit_state/3`, `in_flight/2`, `run_units/0`, `find/2`, `unit?/1`, `systemd_run/5` | about 190 of 2054 lines |
| hidden input | `Application.get_env(:lagrange_loop, :systemctl)` at `packages/lagrange_loop/lib/lagrange/loop/gc.ex:402`, set only by `packages/lagrange_loop/test/lagrange/loop/gc_ttl_test.exs:33` | 1 env read, 2 serial tests |
| tests that stub the unit commands | `git grep -l 'systemctl\|systemd-run\|journalctl' packages/lagrange_loop/test` | 17 files |

The two liveness rules differ for a unit whose state is `activating`,
`reloading` or `deactivating`: the watch counts it live, gc counts it
ended. This change keeps both rules and names the case for a person.

## Decisions

### D1. The interface

`Lagrange.Loop.Units`, `@moduledoc tier: :internal`:

```elixir
@type path :: String.t()          # the PATH to search
@type owner :: String.t()         # a unit name or an OS process id

@spec find(String.t(), path()) :: String.t() | nil
@spec available?(path()) :: boolean()                    # systemd-run and a user manager answer
@spec state(String.t(), path()) :: {:ok, String.t()} | {:error, String.t()}  # ActiveState
@spec alive?(owner(), path()) :: boolean()               # the watch's rule, today's Watch.alive?/2
@spec pid_alive?(String.t()) :: boolean()                # kill -0
@spec listed(String.t(), [String.t()], path()) :: MapSet.t(String.t())  # list-units by pattern and states
@spec result(String.t(), path(), pos_integer()) :: map()  # today's unit_state/3
@spec show(String.t(), [String.t()], path()) :: {:ok, map()} | {:error, String.t()}
@spec stop(String.t(), path()) :: :ok | {:error, String.t()}
@spec run(Path.t(), {String.t(), String.t()}, [String.t()], [String.t()], keyword()) ::
        {String.t(), non_neg_integer()}                  # today's systemd_run/5
```

Each function runs the command and arguments its caller runs today.
Error texts stay word for word, since events and tests carry them.

### D2. Callers keep their rules

- gc asks `Units.state(unit, path)` and counts `{:ok, "active"}` only,
  which is what `is-active` prints for a live unit. Its `PATH` comes from
  `opts[:path]`, default `System.get_env("PATH", "")`.
- The host profile's prepush proof calls `Units.listed/3` with the
  states it lists today (`active`, `activating`).
- warm and the MCP presence call `Units.pid_alive?/1`; the MCP keeps its
  host and own-node checks.

### D3. Order against other changes

This change lands before `collect-ended-loop-units-and-count-only-real-failures`
and `split-the-watch-by-responsibility`, which then add to or move around
`Units` and do not copy the lookups again. With
`hold-a-slot-by-its-live-taker-and-return-it-only-by-its-owner` approved,
its `Slot.live?/1` puts its `ps` call in `Units` too.

## Risks

- A stub `systemctl` in a test that matched the `is-active` argv must
  answer the `show -p ActiveState --value` argv. Only
  `gc_ttl_test.exs` stubs gc; task 1.2 changes its stub and not its
  assertions.
