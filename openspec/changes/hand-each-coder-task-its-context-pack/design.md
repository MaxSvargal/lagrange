## Context

The runner builds a coder's prompt from `ctx` (`Prompt.first/1`). `ctx`
holds `task` (text, `paths`, `apps`, `change`), `brief` (empty when a
skill carries the task), `stall` and `handoff`. Nothing in it says where
the named code is, so a coder opens `tasks.md` and greps.

## Goals / Non-Goals

- Goal: the coder's first message holds the orientation the runner can
  compute from files, within a byte cap.
- Non-Goal: any model call, any index of the tree, any new file kind.

## Decisions

### D1. `Lagrange.Loop.Pack`, pure over files

`Pack.build(worktree, task, opts)` reads only the task map and the
files it names; the same tree gives the same bytes. Blocks, in priority
order: heading, task text and scenario lines (opt `text: true`, set when
`ctx.brief` is empty because a skill carries the task), last red (first
line, at most 400 bytes), then one line per path.

### D2. A path line

`path N lines; `Mod` A-B; `fun/N` at L`. Spans: a module named in the
task text by full or last name, from its `defmodule` line to the line
before the next `defmodule` of equal or lesser indent, else to the end;
when the task names no module in the file, the first six. A test file
lists each scenario id of the task text at its first line. A contract
test path relative to its app resolves under `packages/APP/` or
`apps/APP/`. A missing path reads `not in the tree (a new file)`.

### D3. The cap

`loop: [pack_bytes:]` default 6000. Lines are kept while they fit; the
rest is counted in a final `(pack cut at N bytes, M lines left out)`
line, so a cut is never silent. `0` returns the empty string and the
prompt is the one of today.

### D4. Where it joins

`Runner.context/5` adds `pack:`; `Prompt.first/1` and `Prompt.next/1`
join it after the task body. A ctx without `pack` joins nothing.

### Enforcement

`test/lagrange/loop/pack_test.exs` runs each scenario on a fixture
worktree and on `Prompt.first/1`.

## Reuse record

- `Handoff.brief/3`: the scenario lines. Reused.
- `Tasks.enrich/3`: `paths` (task paths and contract tests) and `apps`.
  Reused unchanged.
- `Prompt` stall section: stays; the pack adds only the first line of
  its finding.

## Evidence

The brief's measure (40 newest coder transcripts, dev1 loop slots) is
190 `sed -n`, 150 `grep -n`, 58 `git grep` calls and 97k characters of
`cat tasks.md` before first edits. Re-measuring failed: this run's
account (dev2) gets `Permission denied` listing
`/home/dev1/.claude/projects/-home-dev1-loops--loop-slots-*`, and the
earlier run's `.bash.py` and `.ctx.py` are not on this account. So no
new transcript number is claimed.

Fixture measure (pack_test S4): a task naming three files, one test and
two scenarios. Orientation rounds a coder needs to reach the first edit
without a pack, counted as one locating call per named path, one per
named module span and one per named function: 8. With the pack: 0 for
those, since each path, span and line is in the first prompt. Expected
effect: the fixed orientation rounds of each named file go away; about
2 to 3 rounds per named path of the 20 to 60, if the brief's rounds are
mostly orientation. That is an estimate, to be checked by the Metric.

## Risks / Trade-offs

- [Pack bytes in every prompt] -> capped by `pack_bytes`, 6000 bytes is
  about 1500 tokens against a 220000 session.
- [Stale span] -> the pack is built at the start of each task from the
  worktree.

## Migration Plan

None. `pack_bytes: 0` restores today's prompt.

## Open Questions

None.
