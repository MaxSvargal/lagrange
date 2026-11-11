## 1. The step

- [ ] 1.1 Write `coding-loop/FR-246/S5` and `S6` first in `ops/test/loop_rehearsal_scope_test.exs`, over a fixture repository with three open changes and a stale `rehearsal.txt` for two; red while `Ops.LoopRehearsal.verdict/2` names every change a `Change:` trailer or path of the branch lists. Then make the `precommit` run judge only the changes the diff touches or a `Change:` trailer of the commit names, and `prepush` the whole set. Verify with `cd ops && mix test test/loop_rehearsal_scope_test.exs`. Fault-injection plan: judge all open changes at `precommit`; S5 fails because it names `x` and `y`. Oracle: a step that judges nothing at `precommit` passes S5 and fails S6, which needs the whole set at `prepush`. {tokens: 25000}

## 2. Land

- [ ] 2.1 Write `coding-loop/FR-246/S7` first in `packages/lagrange_loop/test/lagrange/loop/land_rehearse_test.exs`; red while `mix lagrange.land` fails on a stale rehearsal. Then make the land run rehearse each stale change as the orchestrator actor on the land tree and commit the `rehearsal.txt` files there before its gates. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/land_rehearse_test.exs`. Fault-injection plan: commit nothing after the rehearsal; S7 fails because the tree is dirty at the gates. Oracle: a land that rehearses but runs as the agent actor passes the file check and fails S7's actor assertion. {tokens: 30000}

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-only-the-diffs-rehearsals-at-commit --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
