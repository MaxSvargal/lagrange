## Why

A git call the gates or the loop make can stop on a credential prompt. Neither `Lagrange.Loop.Git.run/3` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:14`) nor the git helpers in `packages/gatehouse*/lib` set `GIT_TERMINAL_PROMPT`. `System.cmd/3` leaves the child the controlling terminal of the node, so a `fetch` or `push` against an HTTPS remote whose credential has expired asks for a username on the terminal of the person who ran `mix precommit`, and the gate waits on an answer nobody knows is wanted. The 2026-11-27 platform review counted 3 of 20 network git sites that turn the prompt off.

`run-the-gates-git-calls-through-one-module` (approved) gives the gates one git runner, `Gatehouse.Git`, and names uniform behaviour across its callers as a later change. This is that change for the prompt.

## What Changes

- `Gatehouse.Git.cmd/3` puts `GIT_TERMINAL_PROMPT=0` and `GCM_INTERACTIVE=never` in the child's environment. A value the caller passes in `env:` wins.
- `Lagrange.Loop.Git.run/3` runs through `Gatehouse.Git.cmd/3`. It keeps its `{:ok, trimmed} | {:error, {status, out}}` shape, so no loop caller changes.
- A git call whose credential is missing then fails at once with git's own message, which the caller already reports as a failed step or a harness fault.

## Non-Goals

- `ssh -o BatchMode=yes` through `GIT_SSH_COMMAND`. Setting it would override a person's own `core.sshCommand`. A shared ssh option set is its own change.
- A timeout on git calls. `bound-every-gate-wait` (approved) gives every child a gate starts a deadline through `Gatehouse.Child`.
- One parser of `git worktree list --porcelain`. The changes that read it (gc and disk ceilings) are in flight.
- Git helpers in packages that take gatehouse only in `:test` (engine, storage, gen) and in `ops`, which `land-every-lane-through-one-queue` (approved) rewrites.

## Impact

- `packages/gatehouse`: `git.ex` and its test.
- `packages/lagrange_loop`: `git.ex`.

## Consumers

- RESHER: `.gatehouse.exs` runs the gates and `config :lagrange_loop` runs the loop; a git call with an expired HTTPS credential fails with git's message instead of waiting on the terminal.
  Cost: none, no call change.
  Escape hatch: pass `env: [{"GIT_TERMINAL_PROMPT", "1"}]` to `Gatehouse.Git.cmd/3`.
- Axonn: `.gatehouse.exs` runs the gates, as above.
  Cost: none.
  Escape hatch: as above.
