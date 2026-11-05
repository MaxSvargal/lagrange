## Context

`Gatehouse.Report` already keeps a catch ledger per step and proposes a
demotion (`@demote` in `packages/gatehouse/lib/gatehouse/report.ex`).
Nothing acts on it, so steps only accumulate. The step list is data in
`ops/lib/gates.ex` and `.gatehouse.exs`, so a budget is a count over
data.

## Decisions

### D1. The budget lives in the gate configuration

`gates: [budget: N]` beside the steps, where N starts at today's count plus the steps open in lanes plus a stated headroom (task 1.2) and falls with each fold toward the target of 30. `mix gates.check` counts
precommit, prepush and openspec.check steps (live and nightly are not
counted; they never block an agent). Alternative: a ceiling file
(rejected: a new ratchet file is the cost this change cuts).

### D2. Fold by the ledger, not by taste

Task 2.1 prints the ledger over the last 56 days. Zero-catch demotion
applies only to `precommit`: a precommit step with zero catches moves to
`prepush`, never out of the gates. Nothing leaves `prepush` or
`openspec.check`, because a product relies on a step there catching what
it rarely sees. Steps a product or the loop relies on carry a `guards:`
value, which `Gatehouse.Report.proposals/4` already turns into "stay":
the obligation lock that archive writes and the reviewer re-checks
(`review-and-land-a-finished-change`, `coding-loop/FR-020` and
`coding-loop/FR-035`), `ash_codegen`, `canary` and `openspec.check`
itself, which RESHER's pipeline runs. A step that caught defects may
merge into a neighbour sharing its compile (for example
`boundary.packages`, `layers`, `package_surface`, `registries` into
`surface`, which `declare-the-public-surface-in-one-place` builds), and
keeps its check and its fixture inside the merged step. The list of
moves is recorded in this design before the move. A demotion moves a
step's cost off the commit path and keeps the budget count; only a merge
lowers the count.

### D3. Quiet by comparing with the last recorded run

The gate already records a pass per tree (`make-the-gates-agree` D6, the
`prepush<TAB>commit<TAB>tree` row of its task 4.1 and the per-step
ledger of `run_with_ledger/3`); this change depends on it. The printer
compares each step's outcome and first finding with that record and
prints only differences. The full log is always written to
`_build/gates/<step>.log`.

`--json` output (`mix gatehouse.run GATE --json`, which the coding loop
parses, `run-a-change-through-a-coding-loop` design "The gate is a
command") is exempt from the 2 KB limit and from the quiet filter: it
prints one line per step with every finding, because a parser, not a
person, reads it.

### D4. Credo hosts the per-file Elixir AST rules only

Only rules that read one Elixir file's AST and need nothing else move:
each such `Gatehouse.SourceRules.*` module (`AshWay`, `OutsideCalls`,
`OwnerLookup`, `StageKills`, `Telemetry`, `Templates`) becomes a `Credo.Check` with the same AST walk, and
`Gatehouse.Complexity` limits map onto Credo's `Refactor.FunctionArity`,
`Refactor.ABCSize` and a function-length check that reads the package
ceilings. Credo runs once for every package.

These stay `Gatehouse.SourceRules` modules, run by the `source_rules`
step:

- shell rules (`Gatehouse.SourceRules.Shell`, `deployment/FR-084`):
  Credo parses Elixir, not shell;
- Markdown doc rules (`Gatehouse.DocRules`): Credo's `SourceFile` is an
  Elixir file;
- diff-scoped rules that judge "a line the diff adds" (the living
  `testing` spec's `source_rules` requirement; `TestHygiene` and
  `NewExports`): Credo has no base ref;
- base-ref rules that compare with the base tree (the `readonly` and
  `TestIntegrity` rules open in `grade-what-an-agent-changed`).

The `Gatehouse.SourceRules` extension point stays public for products:
a product adds its own rule module there (RESHER's change 151, task
7.2, does). A product may enable a framework Credo check from its
`.credo.exs`. Alternative: ex_check to run the steps (rejected: it
replaces the runner, not the checks, and the runner is not the cost).

### D5. The preset is a keyword gate list

`Gatehouse.Steps` already turns a keyword `gates:` into built-in steps.
`Gatehouse.Preset.product/0` returns that keyword list; `use
Gatehouse.Preset, :product` merges the file's deviations over it.

The preset is the product step list as it stands, with each step's
`guards:`; it does not depend on Lagrange's own catch folds (D2). A
step Lagrange demotes from its own precommit because Lagrange never
trips it stays in the preset where a product's tree can trip it; a
change to the preset is its own decision, recorded here.

## Reuse record

- Credo 1.7 (MIT, maintained, the Elixir default) for D4's per-file
  Elixir AST rules; added as a dev and test dependency of gatehouse.
- `Gatehouse.Report.proposals/4` `guards` for D2's steps that stay.
- `Gatehouse.Report` catch ledger for D2.
- `make-the-gates-agree`'s recorded pass for D3.
- `Gatehouse.Steps` keyword gates for D5.
- Rejected: keeping custom AST rules with a shared walker (the walker is
  Credo's `SourceFile`); a second report format for agents (the summary
  line is enough).

## Enforcement

- `testing/FR-1051`: `mix gates.check` in precommit.
- `testing/FR-1062`: a gate output test over a fixture tree.
- `testing/FR-1031`: Credo check tests, one per migrated rule, with the
  rule's old fixtures; the `source_rules` step's existing tests for the
  rules that stay.
- `testing/FR-1032`: preset tests in gatehouse.
- The unenforced ceiling is the existing doc rule; it falls to 0.

## Risks / Trade-offs

- [A rule changes behaviour in the move] each migrated rule keeps its
  old fixture tests, run against the Credo check before the old module
  is deleted.
- [Folding hides a catch] a folded step keeps its check inside the merged
  step; only precommit steps with zero catches and no `guards:` leave the
  commit path, and they go to `prepush`, not out of the gates.
- [The budget blocks a lane's new step] the budget counts the steps open
  in lanes (task 1.2), so a lane that lands one does not fail
  `gates.check`.

## Migration Plan

Budget and quiet output first, then the ledger-driven folds, then Credo
rule by rule, then the preset and the unenforced paragraphs.

## Open Questions

None.
