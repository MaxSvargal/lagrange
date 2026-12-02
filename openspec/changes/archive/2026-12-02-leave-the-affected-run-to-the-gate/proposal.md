## Why

The coder brief tells the coder to run `mix gatehouse.affected --since
HEAD` in the foreground before it hands back
(`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:30,39`,
`role_prompt.ex:19`), and the hook rule `priv/hooks/turn-waits.rules:7`
sends a coder's `mix precommit` there too. The runner then runs the gate,
which runs the same selection again. A coder's affected run took 57
minutes on 217 on 2026-12-01 (reported by the loop's consumer), all of it
repeated by the gate.

The same brief does not name the tree rules that stop coders most, such
as `async: false` with no `# Sync:` reason (`suite_checks.ex:819`) or a
`tmp_dir` tag (`ops/test/gates/package_tmp_dir_run_test.exs`), so each
is learned from a red gate and a repair round.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex:30,39` and `role_prompt.ex:19` name `mix gatehouse.affected`.
- Loop c19a711d finish-gate-2 on 2026-12-01: the only finding was the
  `tmp_dir` tag rule, found by a 1208 s prepush.
- The consumer's report of the same run: the `# Sync:` rule stopped the
  coder twice; one coder affected run took 57 minutes.

## What Changes

- **The coder runs only the focused tests** (`coding-loop/FR-1982`): the
  brief and the hook rule name `mix test` of the test files the task
  edits or names; the affected selection is the gate's.
- **The brief names the rules that stopped coders** (`coding-loop/FR-1983`):
  the brief lists the tree and test rules whose red stopped a coder in
  the last 20 closed tasks, each with its one-line fix.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1982`, `coding-loop/FR-1983` (added).

## Metric

- Coder-run `gatehouse.affected` minutes per closed task: 57 in one task
  on 2026-12-01; target 0, falsified by a coder transcript running it
  (`coding-loop/FR-1982/S1`).

## Impact

- lagrange_loop: `lib/lagrange/loop/prompt.ex`, `lib/lagrange/loop/role_prompt.ex`, `priv/hooks/turn-waits.rules`.
