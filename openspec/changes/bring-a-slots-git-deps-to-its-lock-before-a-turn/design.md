## Context

A loop slot keeps `deps/` and `_build/` across loops (`coding-loop/FR-447`). Its branch also changes inside a loop, with no preparation: a chain's next change (`Lagrange.Loop.Runner` `switch/2`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2397` on the base) and an answer's resumed run (`Worktree.switch/2` in `answer/4`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:5553` on the base). The slot's own preparation runs no mix step on a seat-built host (`coding-loop/FR-2128`). So `deps/<git dep>` can stay at the commit another branch's lock pinned.

## Evidence

- Host 178, 2026-12-08, from the incident report: slot 3's `mix.lock` pins lagrange 755c9d4, `deps/lagrange` HEAD f1d9fe9; mix answered "lock mismatch: the dependency is out of date"; the coder's ask was `missing_machine`.
- Mix's git SCM (`lib/mix/scm/git.ex` `lock_status/1`, Elixir 1.20.4) compares the checkout's `HEAD` and `remote.origin.url` with the lock: a detached checkout of the locked commit fetched from a local path leaves the origin URL as it was and matches.
- `git fetch <local path> <sha>` of an unadvertised commit succeeds with git's default protocol (checked on this host with two scratch repositories).

## Goals / Non-Goals

Goals: one source of truth (`mix.lock`); no lock mismatch reaches an agent's turn or a person; local sources before the network; fail closed into an orchestrator alert. Non-goals: see proposal.md.

## Decisions

- **D1. The check runs in the runner's `start_task/4` and after an answer's switch**, the two points every turn passes after its branch is checked out and the base brought, not in `Slot.switch/4`, which a chain switch and a resumed answer do not go through.
- **D2. Sources, in order: the repository root's `deps/`, the other slots of the pool, the warm seeds.** Each is a `deps/<name>` git checkout; the first holding the commit wins.
- **D3. The fallback is the runner's existing `:refetch`** (`Worktree.prepare/2` with the product's steps), else `mix deps.get`; no new option or environment switch. Tests pass a `:refetch` function, so no test touches the network.
- **D4. A failure parks the run as `harness` with an orchestrator alert keyed `harness:<change>:<task>:slot-deps`**, as `harness_park` does for a red outside the diff.
- **D5. A dependency `deps/` lacks is not checked**: a seat-built host holds no local `deps/`, and the preparation fetches what is absent.

## Risks / Trade-offs

- [The refetch compiles too, heavier than `deps.get` alone] -> it runs only when no local source holds the commit.
- [An unparseable `mix.lock` reads as no git dependency] -> mix fails on it at the turn's first command, which is the branch's own defect, not the slot's.

## Forward review

### Related changes

- `seed-each-packages-dependency-build-into-a-slot`, `seed-every-env-a-slot-compiles`: independent; they seed `_build/`, this one moves `deps/<git dep>`.

### Options

Two-way door: one module and two calls in the runner; removing the calls restores today's behaviour.

### Load and time budget

One `git rev-parse` per git dependency per task start; a `git fetch` from a local path only on a mismatch.

### Complexity

O(git dependencies x sources) on a mismatch, O(git dependencies) otherwise.

### Resource bounds

The objects of the fetched commits in the slot's own `deps/<name>/.git`.

### Recursion and re-entry

A split task's subtasks pass the check again; a synced slot costs one `rev-parse` per dependency.

### Failure and degraded mode

A failed local fetch falls to the refetch; a failed refetch parks the run as `harness` with an orchestrator alert, never an agent turn.

### Security and tenancy

Sources are directories of the same host's loop root and repository; nothing leaves the host before the refetch, which goes through the host's egress as the slot's preparation does.

### Public interface

Event `slot_deps_synced` (`dir`, `deps`: `name`, `from`, `to`, `via`); ask prefix `harness:slot-deps`; alert key `harness:<change>:<task>:slot-deps`.

### Observability

The event per move; the park's ask names each dependency and both commits.

### Second and third step

Hex dependencies by the same check; the watch counts `slot_deps_synced` per slot.
