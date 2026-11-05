## Context

`prepare-the-checkout-a-session-opens` made a session prepare the checkout
it opens in. It chose no stamp: the three steps were taken to be their own
no-op on a prepared checkout. They are not.

MEASURED 2026-11-05 on the owner's macOS laptop (Darwin 25.5), in a linked
worktree of Lagrange whose `deps/` and `_build/` were cloned from the main
checkout, at load average 89 while other agents ran suites, so the wall
times are an upper bound: a satisfied `mix deps.get` took 15.6 s and
17.2 s; the first `MIX_ENV=test mix compile` recompiled everything in
269.9 s although `_build/test` was cloned; a second, no-op one took
62.4 s. The hook adds a dev-env compile the gates never use, so a fresh
worktree compiles twice, and the first compile alone nears the hook's
300 s timeout. Lane worktrees, where no
session opens, are still prepared by hand.

## Decisions

### D1. A stamp per lock and env

`_build/gatehouse_prepared` holds `sha256(mix.lock)` and `test` on one
line. The hook compares it before the first step. A match and an existing
`deps/` run only `mix gatehouse.githooks`, which is fast and keeps the hook
path right after a `git worktree move`. The stamp is written only after all
three steps pass, so a failed or interrupted preparation runs again.

Alternatives: hash `deps/` as well (rejected: a hash over thousands of
files costs what the stamp saves); keep no stamp (rejected by the
measurements).

### D2. Compile in `test`

`mix precommit` runs in `test`. The hook exports `MIX_ENV=test` before
`mix compile` unless `MIX_ENV` is already set in the hook's environment.
Reading the product's `preferred_envs` from `mix.exs` would need Mix
loaded, which the hook avoids before `deps.get`.

### D3. A wait below the timeout, and a named background step

The script runs the steps in a background subshell that writes
`_build/gatehouse_prepare.log` and the stamp, and waits up to 240 s. When
the wait ends first, the context names the checkout, the running step (the
subshell writes the step's name before each step) and the log. 240 s
leaves the hook room inside `hooks.json`'s 300 s timeout to print. The
background subshell is detached with `nohup`, so the session's start does
not kill it.

### D4. Lane worktrees reuse the stamp

`Ops.Lanes.prepare/2` already seeds `_build/test` from the main checkout
in a linked worktree (`seed_builds/2`). It gains a step before that: when
the stamp does not match, clone each `deps/<dep>` the worktree lacks from
the main checkout, run `mix deps.get`, and write the stamp. `mix deps.get`
replaces a dependency whose version mismatches the lock, so the clone only
saves fetches; it never decides what is right.

## Reuse record

- `session-start.sh` and its test's `mix` stub, which logs each command.
- `Ops.Lanes.prepare/2`, `seed_builds/2`, `main_dirs/1` and `clone/2` for
  the copy-on-write clone.
- Mix's own lock check in `mix deps.get`.

## Enforcement

- `testing/FR-1003/S5` and `S7` read the stub's command log, so a hook
  that runs an extra step or env fails.
- `testing/FR-1045/S1` runs a real `mix deps.get` against a fixture
  worktree whose lock names `elixir_make`.
- `docs/agents/testing-runs.md` drops the hand-copy recipe, so no page
  tells an agent to copy `deps/`.

## Risks / Trade-offs

- **A stale stamp.** Someone deletes a dependency in `deps/` by hand and
  the stamp still matches. `mix precommit` then fails with Mix's own
  message, and deleting the stamp forces a full run.
- **A background compile and the agent's first compile meet.** Mix's
  build lock serialises them; the agent waits for it rather than racing.

## Choices made while implementing

- **`trap '' HUP` in place of `nohup`.** D3 names `nohup`; the background
  subshell ignores SIGHUP with `trap '' HUP` instead, so the whole step loop,
  not one command, outlives the session's start. Neither starts a new
  session (`setsid` is not on macOS by default), so a signal sent to the
  hook's process group still reaches the steps.
- **The S4 stub holds `mix compile` on a pipe opened read-write with a 30 s
  read bound.** A hook that waits on compile, as `main`'s does, ends after
  30 s and fails S4 instead of hanging the suite; the test writes and reads
  its pipes through `bash` so no open blocks the BEAM.
- **`Ops.Lanes.prepare_deps/3` runs only in a linked worktree** and unsets
  `MIX_DEPS_PATH`, `MIX_BUILD_PATH`, `MIX_BUILD_ROOT`, `MIX_LOCKFILE` and
  `MIX_EXS` for its `mix deps.get`, so the fetch lands in the worktree's own
  `deps/` against its own lock whatever the calling lane set. The main
  checkout is left to its session hook.
- **The lane writes the hook's stamp after `deps.get` alone.** The spec
  shares one stamp; a session that opens such a worktree later then skips
  `mix compile`, which `mix precommit` runs anyway.

## Open Questions

None.
