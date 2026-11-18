> Superseded in part 2026-11-18 by `run-lagrange-on-the-framework-preset`: the preset bullet moves there; tasks 4.1 and 4.2 keep using the existing `Gatehouse.Preset`.

## Why

The gates cost more than the work they guard. `docs/agents/gates.md`
lists 52 steps: 22 in `mix precommit`, 10 more in `mix prepush`, 19 in
`mix openspec.check` and 1 live. Over the last wave's 30.35 lane-hours,
agents sat blocked on a gate for 9.68 h (31.9%); `mix precommit` ran 150
times with a median of 130 s, a p90 of 509 s and a maximum of 1,428 s,
and 6 of 128 foreground runs hit the 600 s tool timeout (MEASURED
2026-11-05 from the lane transcripts, research-experience section 1).
Each full precommit log is about 48 KB, mostly `warned` lines that did not
change; 202 of 229 runs were piped through `tail` or `grep` to find the
one line that mattered. The `mix openspec.check` run of this change
printed 9 `reported:` lines and two `warned` steps over files it did not
touch.

The process tooling is larger than the five smaller runtime packages
together: gatehouse 19,552 `lib` lines, gatehouse_openspec 4,466 and
ops/lib 3,900. Three of its parts are what Credo's check API exists for:
`Gatehouse.SourceRules` (1,693 lines with its 9 rule modules under
`packages/gatehouse/lib/gatehouse/source_rules/`), `Gatehouse.Complexity`
(471) and `Gatehouse.DocRules` (454). Credo is not in `mix.lock`.
39 rule paragraphs in `CLAUDE.md` and `docs/agents/` are tagged
`(unenforced)` (`docs/agents/unenforced-rules.ceiling`), and the last
check counted 40.

A product copies the gate list: Reelsberry's `.gatehouse.exs` is 51
lines naming 7 Gatehouse.OpenSpec and gen modules, Axonn's 175.

## What Changes

- **A step budget.** The gate list holds at most a stated number of
  steps across precommit, prepush and openspec.check: today's count plus
  the steps open in lanes plus headroom, lowered with each merge toward
  30. `mix gates.check` fails a list over budget, naming the budget and
  the steps added since it was met.
- **Steps that caught nothing fold.** `Gatehouse.Report`'s catch ledger
  picks them: a precommit step with no catch in its window and no
  `guards:` moves to prepush, and a step that caught defects may merge
  with its neighbour. Nothing leaves prepush or openspec.check; the
  obligation lock, `ash_codegen`, `canary` and `openspec.check` carry a
  `guards:` value and stay.
- **Quiet output.** A gate run prints the failed steps with their first
  finding, and one summary line. A `warned` step whose finding did not
  change since the last recorded run prints nothing; the full log goes
  to a file the summary names. `--json` output, which the coding loop
  parses, keeps every finding.
- **Credo hosts the per-file Elixir AST rules.** Those source rules and
  the `complexity` limits become Credo checks run by one `credo` step;
  each keeps its message and requirement id. Shell rules, Markdown doc
  rules, rules over the lines a diff adds and rules that read the base
  ref stay `Gatehouse.SourceRules` modules, and that extension point
  stays open to products.
- **The unenforced rules get an owner.** Each of the 39 paragraphs is
  listed with an owner and becomes a check or leaves the docs; one with
  no owner stays tagged. The ceiling falls with each one handled.
- **A product preset.** `use Gatehouse.Preset, :product` in a product's
  `.gatehouse.exs` gives the standard steps; the file lists only
  deviations.

## Non-Goals

- Running gates in the background or before hand-back.
  `hand-back-a-lane-after-a-trial-merge` owns that.
- Classifying failed tests. `spend-fewer-heavy-runs` owns the rerun.
- Distinguishing `warned` from `ok`. `stop-the-gates-reporting-green`
  owns step outcomes; this change only stops printing unchanged ones.

## Metric

- Gate steps: 52 today; target 30 or fewer, by merges only (a demotion
  to prepush moves cost off the commit path but keeps the count).
- Gate output reaching the agent on a passing precommit: about 48 KB
  today; target under 2 KB.
- Median precommit wall time: 130 s today; target under 45 s for the
  commit-time subset, `MEASURED` on the same machine.
- Gatehouse `lib` lines for AST rules: 2,618 today; target: less the
  lines of the rules that move to Credo, `MEASURED` after task 3.2.
- Unenforced rule paragraphs without an owner: 39 today; target 0.
- A product's `.gatehouse.exs`: 51 lines (Reelsberry) today; target 20 or
  fewer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1051` to `testing/FR-1032`.

## Impact

- `packages/gatehouse`: `Gatehouse.Gates`, `Gatehouse.Report`,
  `source_rules/`, `complexity.ex`, `doc_rules.ex`, a new
  `Gatehouse.Preset`, the `credo` dependency.
- `ops/lib/gates.ex`, `.gatehouse.exs`, `docs/agents/gates.md`
  (generated), `docs/agents/*.md` (unenforced paragraphs).
- Products: `.gatehouse.exs` may shrink to the preset; no change is
  forced.
