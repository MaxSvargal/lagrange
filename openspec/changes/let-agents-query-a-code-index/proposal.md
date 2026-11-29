## Why

The owner wrote on 2026-11-28 (translated): "Can we help the platform's
agents and raise their efficiency? More meta-programming? Make an optimistic
12-hour plan and stick to it."

Evidence (orchestrator, 2026-11-28, counted by `~/lanes/.bash.py` over the
40 newest coder transcripts under
`/home/dev1/.claude/projects/-home-dev1-loops--loop-slots-*`): coders found
code with `grep` and `sed -n` and read about 560,000 characters of that
output in 40 sessions, about 14,000 per session, each one a tool result that
every later turn of the session re-reads from the cache. Nothing in the
repository answers "where is this module, who calls it, which test covers
it" in one bounded line list: the coder prompt names only `mix lagrange.focus`
and `mix gatehouse.heavy`
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:44`).

## What Changes

- **`coding-loop/FR-1874`: a code index.** `Lagrange.Loop.CodeIndex` records,
  per tracked `.ex` and `.exs` file, its modules with lines, public
  functions with arity and line, the modules and `Module.function` calls it
  names (aliases resolved) and the requirement ids it cites, plus the test
  path each contract scenario names. It is one term file under `_build/`,
  never in git, and a rebuild reads only files whose size or mtime changed.
- **`coding-loop/FR-1874`: `mix lagrange.where QUERY`.** It prints a bounded
  answer (at most 40 lines) for a module, `Module.function[/arity]`, a file
  path, a requirement or scenario id or a bare function name.
- **`coding-loop/FR-1875`: the coder prompt names that one command** in its
  `<long_jobs>` block.

## Non-Goals

- Compiler-exact data. The index reads source text, not beams or xref, so
  macro-generated functions and dynamic calls are absent (design D1).
- A language server, semantic search or an index of non-Elixir files.
- Quiet tools, the round cap and price-weighted spend (lane
  lgagenttools-1128) and steward rules (lane lgautonomy-1128).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-1874`, `coding-loop/FR-1875`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/code_index.ex` and
  `packages/lagrange_loop/lib/mix/tasks/lagrange.where.ex` (new).
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and its fixture
  `packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/code_index_test.exs` and
  `packages/lagrange_loop/test/lagrange/loop/code_index_prompt_test.exs` (new).

The app touched is `lagrange_loop`.
