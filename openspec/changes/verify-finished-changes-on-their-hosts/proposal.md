## Why

On 2026-12-29 about 190 changes had one task left, and most of those tasks
are not code: a converge of a real host, a reading of a week of logs, or a
timing of a gate on a quiet machine. The code of these changes is on `main`
and tested, but the open task keeps each change open, so the list of open
changes no longer shows what is left to build
(`openspec/changes/archive/2026-12-29-admit-only-ready-worktrees/tasks.md:24`
is one of them).

The owner asked on 2026-12-29 to close these changes and to move their
heavy checks into a separate change.

## What Changes

- Each task that only converges a host, measures one, or reads a running
  loop moves here from the change that built the behaviour, and that change
  is archived (`verification/FR-10633`).
- A task keeps its text and names its source, `(from CHANGE N.M)`. The
  source's design and evidence stay in its archive directory.
- A result is recorded where the task says. A result that misses its target
  becomes a draft change.

## Non-Goals

- New behaviour. A task here that turns out to need code goes to its own
  change.
- Steps in a product's repository: `adopt-finished-platform-changes-in-the-products`.

## Impact

- `docs/agents/measurements.md` and `docs/measurements/`: the figures.
- The hosts named in each task, by a converge a person approves.
