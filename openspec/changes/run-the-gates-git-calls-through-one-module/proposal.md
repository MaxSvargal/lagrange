## Why

The two gate packages start `git` in 144 places and have no module for
it. `git grep 'System.cmd("git"'` over `packages/gatehouse/lib` and
`packages/gatehouse_openspec/lib` finds 98 and 46 sites in 94 files
(MEASURED 2026-11-24 on `526adf831`), and 39 files each define their own
private `git`/`git_lines` helper (40 helpers). The helpers disagree on
everything a caller needs to know:

- **Six result shapes.** The raw `{out, status}` tuple
  (`packages/gatehouse/lib/gatehouse/gates.ex:1304`,
  `packages/gatehouse/lib/gatehouse/push.ex:77`), `{:ok, trimmed} |
  {:error, text}` (`packages/gatehouse/lib/gatehouse/base.ex:562`), `{:ok,
  untrimmed} | {:error, text}` (`packages/gatehouse/lib/gatehouse/changed_files.ex:28`),
  `{:ok, text} | :error` (`packages/gatehouse/lib/gatehouse/handback.ex:441`),
  a string or `nil` (`packages/gatehouse/lib/gatehouse/friction.ex:76`),
  and a list of lines (`packages/gatehouse/lib/gatehouse/review/diff.ex:58`).
  `packages/gatehouse/lib/gatehouse/tests/affected.ex:361` matches
  `{out, 0} =` and crashes on any other status.
- **Three ways to pick the executable.** A bare `"git"` at 144 sites,
  `Gatehouse.Executable.command("git")` at 4
  (`packages/gatehouse/lib/gatehouse/handback/reap.ex:106`), and
  `Config.override(:git) || "git"` at 2
  (`packages/gatehouse/lib/gatehouse/worktrees.ex:150`). The moduledoc of
  `packages/gatehouse/lib/gatehouse/executable.ex:1` says why the bare name
  costs: `System.cmd/3` searches `PATH` on every call through the node's one
  file server, and writers that run git side by side queue there.
- **Two private memo schemes.** `source_rules/new_exports.ex:234` and
  `source_rules/test_hygiene.ex:301` wrap their call in
  `Gatehouse.SourceCache.once/2`; no other helper can reuse a result.

A reader cannot tell what a failed git call does without opening the
helper of that file, a new module writes helper number 41, and the
executable cache that exists reaches 4 of 153 calls.

`rebuild-the-gates-on-one-check-kernel` (approved, 0 of 38 tasks) computes
the file index, base and changed files once per run (`verification/FR-1285`)
and counts direct `git ls-files` calls (`verification/FR-1289`). It does not
give the other git calls a home, so this change is the runner its run
context can sit on, not a second run context.

## What Changes

- **`Gatehouse.Git`** (`gates/FR-077`), a public module with `cmd/3`,
  `run/3`, `lines/3` and `executable/1`, one result shape per function,
  the executable taken from `Gatehouse.Executable` unless a `git:` option or
  the `:git` override names another.
- **The 40 private helpers become calls to it.** Each helper's callers keep
  the shape they read today: a raw-tuple helper calls `cmd/3`, an `{:ok, _}`
  helper calls `run/3` with the trim it did, a lines helper calls `lines/3`.
  No caller's behaviour changes; a helper whose only job was the call is
  deleted.
- **A source rule keeps it that way.** `git_through_one_module` reports a
  `System.cmd` of git in `packages/gatehouse*/lib` outside `Gatehouse.Git`
  unless the file is listed in `ops/seams.exs`. The list starts with the
  files whose inline calls this change does not move and only shrinks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: the gate packages run git through one module (`gates/FR-077`).

## Impact

- `gatehouse`: new `lib/gatehouse/git.ex` and its test; the 40 helpers in 39
  files of `gatehouse` and `gatehouse_openspec`; a new rule in
  `Gatehouse.SourceRules`; `api.snapshot` and `surface.baseline` gain the
  module.
- `ops/seams.exs`: a `git_through_one_module` row listing the files still
  holding inline calls.
- No change to any git command line, exit status, message or output.

## Non-Goals

- Changing what any call runs or returns to its caller. Uniform error
  handling (for example `packages/gatehouse/lib/gatehouse/tests/affected.ex:361` crashing on a failed diff) is a
  behaviour change for a later change.
- The run context of `rebuild-the-gates-on-one-check-kernel`: which changed
  files a run computes, and caching git results across steps.
- `Lagrange.Loop.Git` in `lagrange_loop` (`packages/lagrange_loop/lib/lagrange/loop/git.ex:14`):
  it can delegate to `Gatehouse.Git.run/3` in a change of the loop.
- Moving all 104 inline call sites: the rule's list holds them, and each
  later edit of such a file can drop its row.

## Consumers

- `gatehouse` and `gatehouse_openspec` are the callers; every product that
  runs their gates runs the same calls unchanged.
  Cost: one module, its test, one source rule and one seam row.
  Escape hatch: a file that must start git itself is listed in the seam row
  with a reason.
