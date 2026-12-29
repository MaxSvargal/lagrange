## Why

The owner asked on 2026-12-14 (translated): "forbid coders doing in
Elixir what the database can do itself; best practices for compact code
and metaprogramming so coders write as little code as possible, with
performance in mind; our review passed low-quality code - fix the
reviewer, take the best reference prompts". The review that passed
`packages/lagrange_loop/lib/lagrange/loop/vitals.ex:38` is the case.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/vitals.ex` (landed
  2026-12-06) reads every event, item and hold (`Ash.read!(Item)` over
  249k rows) and filters them in Elixir; `mix lagrange.loop metrics` and
  `status` time out. It passed review.
- The last 24 reviewer turns in six hours ran on `light_reviewer:`
  (sonnet), with 2 to 6 tool calls, about 2k output tokens and half a
  minute each: too little to read a real diff.
- The `lagrange-reviewer` skill judged spec conformance, tests and
  process only and said "Skip style: the gates own it"; no gate and no
  review question owned database work done in Elixir, unbounded reads,
  N+1, duplication or code an existing DSL or helper gives.

## What Changes

- **`coding-loop/FR-10143`:** a diff that adds or changes library code
  takes the standard reviewer (opus), never the light one; the reviewer's
  prompt carries the diff stat; a `pass` read with fewer `Read` calls than
  library files changed is `unknown` and asked again.
- **`coding-loop/FR-10144`:** a "Code quality" pass in `lagrange-reviewer`
  (`SKILL.md` section 3 and `references/code-quality.md`), from Google's
  "What to look for in a code review" and the Ash and Ecto docs, with
  blocking findings for database work done in Elixir, unbounded reads,
  copies and misplaced metaprogramming; the loop's reviewer prompt asks for
  it; two evals (a vitals-shaped diff to block, its query form to pass).
- **`gates/FR-1991`:** the source rule `elixir_filter` names a full read
  piped or passed into an `Enum` filter, count, find, group or `length`;
  today's hits sit in `ops/baselines/elixir_filters.tsv`, a baseline that
  only falls. The root-walk rule's baseline code becomes the shared
  counted-rule code both use.
- **Coder rules:** a "Code economy" section in `lagrange-lane-protocol`,
  the rules every coder loads.

## Non-Goals

- Fixing `vitals.ex` or the store resources (another lane).
- Fixing the baseline's hits: the census lists them for the loops.
- A gate for N+1, unbounded reads or duplication: the reviewer judges them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10143`, `coding-loop/FR-10144` (added).
- `gates`: `gates/FR-1991` (added).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner`, `Lagrange.Loop.Finish`,
  `Lagrange.Loop.Turn.Review`, `Lagrange.Loop.Stand.Fixture`.
- `lagrange_ops`: `Ops.Gates.SourceRules.Core`, `ops/baselines/elixir_filters.tsv`.
- `gatehouse_openspec`: the `lagrange-reviewer` and
  `lagrange-lane-protocol` skills.
