## Why

Measured on a product loop, 2026-12-19: five changes started 10-25 held every dependent change for weeks. One had only `{later:}` tasks left, two had one gate task each, and one had its last screens held on another change. The runner counts a dependency as landed only once it is archived, and a change with an open task that waits on another change never finishes, so nobody's move ever came (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1129`, `packages/lagrange_loop/lib/lagrange/loop/blocked.ex:352`). The status gave no line that said so.

A second case of the same class, the orchestrator's tick of 2026-12-19: a change with every task ticked was archived by the lander, and its precommit refused the landing on the `readonly` step, because the archive moves read-only paths (`openspec/specs`, the change's `contract/` files the branch added). The finish repair a coder then got could never pass (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex:162`), and the archive went to a person.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `finish/3` on base `9f5ba883d7`: a change reaches `arrived/3` only when `mine == []` and every task is ticked or deferred; a run held on `change:X` leaves `{change, :waiting}` in `done` and a non-deferred open task, so it never does.
- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`, `lifted?/4`: a `change:X` hold lifts only once X is archived or every task of X is ticked or deferred.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex`, `moved?/4` and `synced/5`: a moved file passes only when its blob equals the fork's, and the specs only when replayed over the fork's tree; a contract file the branch added, or a fork the base moved past, makes the archive a `readonly` finding.
- The product's run `b6966e86` of `195-make-controls-web-native-first`: "finish-gate-1: refused - refused for gaming: readonly".

## What Changes

- **`coding-loop/FR-10298`: a change whose rest waits on another change moves it to a follow-up and is archived.** When at least one task is ticked and every open task is deferred by `{later:}` (`verification/FR-9167`) or held by a `held` verdict naming `change:X`, the runner writes a draft `<change>-followup` holding the held tasks, depending on each holder, removes those tasks from the change, withdraws their held runs, records a `followup` event (`coding-loop/FR-041`) and finishes the change through the normal archive path (`coding-loop/FR-640`). A deferred task stays listed in the archived change, as `verification/FR-9167` asks.
- **`coding-loop/FR-10299`: `status` lists the archive-ready changes and why each is not archived.** One line per open change whose every task is ticked or deferred, or whose rest waits on another change, with the change's last finish event (parked, archive refused, landing returned, archived but not landed), or that no finish has run.
- **`verification/FR-9202`: an archive commit is the archive tool's act.** Beside `verification/FR-9155`, a read-only path that only one commit since the fork changed passes the `readonly` step when that commit deletes a change directory and its tree is exactly `Gatehouse.OpenSpec.Archive` replayed on its parent. Any other edit of those paths, in the archive commit or after it, is still refused.

## Non-Goals

- Moving `{later:}` tasks out of a change with no held task: such a change already finishes and keeps them listed (`verification/FR-9167`).
- The `brief` line: `mix lagrange.loop status` is what the tick reads.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10298`, `coding-loop/FR-10299`, beside `coding-loop/FR-640` and `coding-loop/FR-2635`.
- `verification`: `verification/FR-9202`, beside `verification/FR-9155`.
