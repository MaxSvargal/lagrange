## Context

The metric section of `run-fewer-quieter-gates-within-a-budget` states
five numbers with targets. Two targets were relaxed in cb0f3691 because
Credo cannot host shell rules, Markdown doc rules, rules over the lines a
diff adds or rules that read the base ref (`run-fewer-quieter-gates-within-a-budget`
D4). This change exists so the relaxation is checked against measured
numbers instead of staying an assumption.

## Decisions

### D1. Measure after the archive, on one machine

The measurement starts only when `run-fewer-quieter-gates-within-a-budget`
is archived (`depends_on`), so every task of it, including the Credo move
(task 3.2), is in `main`. All five numbers are taken on the same machine
in one session, with the machine's scheduler count recorded, so the wall
time compares with the 130 s baseline.

### D2. How each number is measured

- Gate steps: `mix gates.check` step count across precommit, prepush and
  openspec.check.
- Output on a passing precommit: bytes of standard output of
  `mix precommit` on a clean tree, after one warm run.
- Median precommit wall time: median of five runs of `mix precommit` on
  a clean tree with only the commit-time subset, after one warm run.
- AST rule lines: `wc -l` over the `Gatehouse.SourceRules` modules that
  remain plus the Credo checks under `packages/gatehouse/lib`, and the
  same for the 2,618 baseline's file list at the change's base commit.
- Unenforced rules: `mix docs.rules`'s unenforced count, and how many of
  them name an owner.

### D3. A missed target gets a decision, not silence

For each missed original target (1,200 lines; 0 unenforced), the task
writes one decision here: keep the target and file a draft change with
the plan to reach it, or confirm the relaxed target, naming the rules
that cannot move and their line count.

## Reuse record

- `mix gates.check`, `mix docs.rules`, `mix precommit`: the measures, as
  `run-fewer-quieter-gates-within-a-budget` defined them.
- `docs/agents/measurements.md`: the record format.

## Risks / Trade-offs

- **Wall time depends on the machine's load.** D1 measures with no other
  lane running and records the load average beside each run.

## Open Questions

None.
