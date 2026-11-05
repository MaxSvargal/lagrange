## Context

`Gatehouse.Report` already keeps a catch ledger per step and proposes a
demotion (`@demote` in `packages/gatehouse/lib/gatehouse/report.ex`).
Nothing acts on it, so steps only accumulate. The step list is data in
`ops/lib/gates.ex` and `.gatehouse.exs`, so a budget is a count over
data.

## Decisions

### D1. The budget lives in the gate configuration

`gates: [budget: 30]` beside the steps. `mix gates.check` counts
precommit, prepush and openspec.check steps (live and nightly are not
counted; they never block an agent). Alternative: a ceiling file
(rejected: a new ratchet file is the cost this change cuts).

### D2. Fold by the ledger, not by taste

Task 2.1 prints the ledger over the last 56 days. A step with zero
catches moves to the nightly digest; a step that caught defects merges
into a neighbour sharing its compile (for example `boundary.packages`,
`layers`, `package_surface`, `registries` into `surface`, which
`declare-the-public-surface-in-one-place` builds). The list of moves is
recorded in this design before the move.

### D3. Quiet by comparing with the last recorded run

The gate already records a pass per tree (`make-the-gates-agree`). The
printer compares each step's outcome and first finding with that record
and prints only differences. The full log is always written to
`_build/gates/<step>.log`.

### D4. Credo as the host

Each `Gatehouse.SourceRules.*` module becomes a `Credo.Check` with the
same AST walk; `Gatehouse.Complexity` limits map onto Credo's
`Refactor.FunctionArity`, `Refactor.ABCSize` and a function-length check
that reads the package ceilings; doc rules become a Credo check over
Markdown files listed in `.credo.exs` `included`. Credo runs once for
every package. Alternative: ex_check to run the steps (rejected: it
replaces the runner, not the checks, and the runner is not the cost).

### D5. The preset is a keyword gate list

`Gatehouse.Steps` already turns a keyword `gates:` into built-in steps.
`Gatehouse.Preset.product/0` returns that keyword list; `use
Gatehouse.Preset, :product` merges the file's deviations over it.

## Reuse record

- Credo 1.7 (MIT, maintained, the Elixir default) for D4; added as a
  dev and test dependency of gatehouse.
- `Gatehouse.Report` catch ledger for D2.
- `make-the-gates-agree`'s recorded pass for D3.
- `Gatehouse.Steps` keyword gates for D5.
- Rejected: keeping custom AST rules with a shared walker (the walker is
  Credo's `SourceFile`); a second report format for agents (the summary
  line is enough).

## Enforcement

- `testing/FR-1029`: `mix gates.check` in precommit.
- `testing/FR-1030`: a gate output test over a fixture tree.
- `testing/FR-1031`: Credo check tests, one per migrated rule, with the
  rule's old fixtures.
- `testing/FR-1032`: preset tests in gatehouse.
- The unenforced ceiling is the existing doc rule; it falls to 0.

## Risks / Trade-offs

- [A rule changes behaviour in the move] each migrated rule keeps its
  old fixture tests, run against the Credo check before the old module
  is deleted.
- [Folding hides a catch] a folded step keeps its check inside the merged
  step; only steps with zero catches leave the commit path.

## Migration Plan

Budget and quiet output first, then the ledger-driven folds, then Credo
rule by rule, then the preset and the unenforced paragraphs.

## Open Questions

None.
