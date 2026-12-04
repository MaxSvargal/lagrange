## Why

A new linked worktree has no `deps`, `_build` or `node_modules`, and the
plugin's `SessionStart` hook
(`packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh:122`)
only copies one that links elsewhere. So each new session fetches and compiles
everything from nothing, or an agent links the main checkout's directories by
hand, and a linked `deps` resolved path dependencies two ways and failed
Axonn's lock check on 2026-11-24. The main checkout already holds a built
copy; a copy-on-write clone of it costs seconds on APFS and on Linux file
systems with reflinks, and a plain copy elsewhere.
The operator, 2026-11-24, choosing all three automation proposals: "All three. Take Linux into account too."

## Evidence

- 2026-11-24, Axonn orchestrator worktree: a symlinked `deps` failed
  `mix deps.loadpaths` with "different specs" for a path dependency until it
  was replaced by an APFS clone.
- Every lane brief carries the same three setup steps by hand.

## What Changes

- In a linked worktree, before `deps.get`, the hook clones each of `deps`,
  `_build` and the `node_modules` beside each tracked `package.json` that the
  worktree lacks and the main checkout holds: `cp -c` (macOS), then
  `cp --reflink=auto` (Linux), then `cp -R`. A cloned `_build` drops the
  main checkout's prepare stamp and its `compile.erlang` manifests, which name
  the main checkout's sources. The context names each directory cloned.
- `testing/FR-1507` says so.

## Non-Goals

- Installing the plugin in a project that enables it but has not installed it;
  a project may run the pinned kit's script from its own `SessionStart` hook.

## Decisions

- 2026-11-24, operator: approved with the two other automation changes of the
  day (`supersede-an-earlier-detached-remote-run`,
  `refresh-dependencies-weekly-on-the-loop-host`), Linux included. Recorded
  here as given.
- The main checkout is the parent of the absolute `--git-common-dir`; a bare
  common directory clones nothing.
