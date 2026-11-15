## Why

The pre-commit hook (`packages/gatehouse/priv/githooks/pre-commit`,
`verification/FR-1101`) runs only `mix format` on the staged Elixir
files, yet on 2026-11-09 a person commit took 13 to 60 minutes. `mix
format` loads the project's `.formatter.exs` and its `import_deps`,
which starts a compile of the dev environment. In a fresh worktree
that is a cold full compile, and cloning `_build/dev` from a warm
worktree did not avoid it. A commit that waits an hour is a gate the
user pays for in time, and the format step buys nothing a cheaper
check does not.

## What Changes

- Find why `mix format` compiles in the hook: which `import_deps`
  entry, plugin or path dependency forces it, and why a cloned
  `_build/dev` does not satisfy it (stale mtimes, a different path,
  a lock stamp).
- Make the hook's format step compile nothing: format with a
  formatter configuration that needs no compiled dependency, or reuse
  the build the worktree already has. A file the hook cannot format
  without a compile is left as it is and named, never a reason to
  start one.
- Keep `verification/FR-1101` as it reads: staged files with no
  unstaged edits are formatted and staged again; partly staged files
  are refused with the commands that fix them.

## Non-Goals

- Dropping the format step or moving it to the push.
- Speeding up `mix compile` itself.
- Changing what `mix precommit` checks.

## Impact

- `packages/gatehouse/priv/githooks/pre-commit` and, if the cause is
  there, the formatter configuration the hook uses.
- The hook is a protected path: its edit waits for a person or the
  orchestrator under standing permission 3 (a patch that removes a
  false positive and loosens nothing).

## Cause

MEASURED 2026-11-12 in the lane worktree `commit-hook`, whose `_build/`
`gatehouse.lane.new` cloned from the main checkout, Elixir 1.20.4:
`MIX_DEBUG=1 mix format packages/gatehouse/lib/gatehouse/push.ex` took
91.7 s. It ran `loadpaths`, and `deps.loadpaths` compiled every path
dependency in full (`gatehouse` 203 files, `lagrange_kernel` 319,
`lagrange_engine` 412, 28 packages in all). A second run took 13.6 s,
`deps.loadpaths` still running `mix compile` in each of the 28.

- What forces the compile: the `Phoenix.LiveView.HTMLFormatter` plugin
  in `packages/lagrange_web_kit/.formatter.exs` and
  `packages/lagrange_admin_kit/.formatter.exs`. The root `.formatter.exs`
  lists `packages/*` as subdirectories, so every run evaluates them, and
  `mix format` compiles the project before it loads a plugin unless it
  gets `--no-compile`. A formatter configuration without plugins starts
  no compile, path dependencies or not.
- Why the clone does not satisfy it: each `compile.elixir` manifest
  records the absolute project directory
  (`/Users/.../lagrange/packages/gatehouse` in the main checkout's), and
  a manifest written at another path recompiles every source. A scratch
  project copied with `cp -c -R`, and again with `-p` to keep mtimes,
  recompiled all files at the new path and none at the old one.
- `mix format --no-compile` on the same file took 5.5 s and compiled
  nothing. With an empty build path it compiled nothing and failed with
  "Formatter plugin Phoenix.LiveView.HTMLFormatter cannot be found".

## After the fix

MEASURED 2026-11-15 on the owner's Mac (14 cores, load 70 to 80), in
the lane worktree `hook-format-inputs` that `gatehouse.lane.new` made
with a cloned `_build/`: the hook with `--no-compile`, run on one staged
`.ex` file (`packages/gatehouse/lib/gatehouse/push.ex` with two blank
lines added), took a median 1.83 s over five runs (1.64 to 1.85 s),
formatted and staged the file, and compiled nothing. The task 2.1 commit
in the same worktree, which ran the hook on a staged test file, took
7.96 s in all.

## Related

`steady-the-commit-and-push-gates`, `speed-up-the-dev-loop` and
`prepare-a-worktree-once-per-lock` are in progress and do not own
the hook's compile; this change does not edit them.
