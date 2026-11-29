## Context

A coder finds code with grep and sed. The facts it wants (file and line of a
module, its public functions, callers, covering tests, the test a scenario
names) are all in the checkout's sources and contracts. The prompt has no
command for them (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:44`).

## Evidence

- Owner, 2026-11-28 (translated): "Can we help the platform's agents and
  raise their efficiency? More meta-programming? Make an optimistic 12-hour
  plan and stick to it."
- Orchestrator, 2026-11-28: about 560,000 characters of `grep` and `sed`
  output in the 40 newest coder transcripts (`~/lanes/.bash.py`).

## Decisions

### D1 Source text, not beams

The index parses source lines with regular expressions: `defmodule`, `def`
and `defmacro`, `alias` (plain, group and `as:`), `Module.function(` calls
and requirement ids. Beams and xref need a finished compile of the whole
tree, which a slot on 130 under load 90 cannot afford before every question,
and they miss test files. The cost is stated in the answer's contract:
macro-generated functions and calls through a variable are absent, `import`ed
calls are not attributed, and a `def` with several arities from default
arguments is listed once with its highest arity.

### D2 One term file under `_build/`, rebuilt on each call

`_build/lagrange_code_index.term` holds the index; `build/2` lists tracked
files with `git ls-files`, keeps the entry of every file whose size and
mtime are unchanged and parses the rest, so a rebuild after a landing costs
a stat per file. A file that does not decode is rebuilt from scratch. The
file is never in git because `_build/` is untracked.

### D3 Callers and tests are derived

A module's callers are the non-test files that name it (after alias
resolution); its tests are the test files that name it. A function's callers
are the files holding a `Module.function` call. A scenario id lists the
`test:` path of each contract that names it (under `packages/APP/` when the
contract has `app:`) and every file that cites the id.

### D4 Bounded answers

Each section prints at most 12 rows and then `... N more`, so an answer stays
near 40 lines however large a module's fan-in is.

## Consumers

- A coder in a loop slot, through `mix lagrange.where` named in its prompt.
  - Cost: a `git ls-files` and a stat per source file per call, and a parse
    of the changed ones; the first call parses the whole tree once.
  - Escape hatch: grep still works; nothing refuses it.
- A lane agent or person, through the same task.
  - Cost: as above.
  - Escape hatch: delete `_build/lagrange_code_index.term`.

## Metric

| Item | Baseline (MEASURED 2026-11-28) | Target |
|---|---|---|
| characters of grep and sed output in 40 coder transcripts | about 560,000 | under 280,000 |
