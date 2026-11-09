## Why

`mix lagrange.land` (`coding-loop/FR-249`, `coding-loop/FR-251`) merges
`origin/main` into the land tree. On 2026-11-10 a main whose `mix.lock`
moved `ex_sandbox` to v1.12.2 was merged, and `mix precommit` failed with
"Unchecked dependencies ... lock mismatch ... run mix deps.get". The
person ran `mix deps.get` by hand and reran the command.

## What Changes

- After each merge into the land tree (the branches, and each
  `origin/main` merge), `mix lagrange.land` runs `mix deps.get` before
  the gates in every directory whose `mix.lock` the merge changed
  (`coding-loop/FR-255`).
- A failing `mix deps.get` stops the command with its output and a fix
  line, like a failing gate.

## Non-Goals

- A new `Ops.Gates` step (gate freeze, 2026-11-09).
- Fetching deps when no lock changed.

## Capabilities

### New Capabilities
- `coding-loop`: `coding-loop/FR-255`, the land tree's deps follow its
  lock files.

### Modified Capabilities

## Impact

- `ops/lib/land.ex`, `ops/test/land_test.exs`.
- Process only: no product user sees it.
