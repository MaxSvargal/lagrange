## 1. The overload split

- [ ] 1.1 Write `coding-loop/FR-1973/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/hotfix_red_test.exs` from fixture stream rows and reports, with the fake queue and lane starter of `verdict_react_test.exs`; S1 red on the base (the row is `code` and a lane starts). Then add the hotfix rows and the `overload` class of design D1 and D2 to `Lagrange.Loop.VerdictClass` and its rule to `Lagrange.Loop.VerdictReact`. {tokens: 45000} {tier: standard}
  Fault-injection plan: class a row `overload` when any failed test passed alone (not every); S3's row with one test failing alone is requeued and fails. Second: drop the same-tree check; S4 queues a second check and fails.
  Oracle: S1 and S2 assert the queued check's tree and that the lane starter was not called, so a rule that both requeues and starts a session fails; S4 asserts nothing is queued.
  Verify: `mix test test/lagrange/loop/hotfix_red_test.exs test/lagrange/loop/verdict_class_test.exs test/lagrange/loop/verdict_react_test.exs` in packages/lagrange_loop; the existing classifier tests unchanged and green.

## 2. The repair session

- [ ] 2.1 After 1.1, write `coding-loop/FR-1974/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/hotfix_repair_test.exs`, on a tmp git repository with a red tree, a log fixture holding `fails alone:` and compile warnings, and repair branches built by the test; red after 1.1 (no hand-back check exists). Then add the repair brief, the key and bound, and the hand-back check of design D3. {tokens: 50000} {tier: standard}
  Fault-injection plan: allow any deletion in a test file; S2's diff that deletes an `assert` line is accepted and fails. Second: skip the golden writer check; a case in S1's file where a golden is edited by hand is accepted and fails.
  Oracle: S3 asserts acceptance only for the two definitions the log names; the same diff plus one more deleted function is refused in the same file.
  Verify: `mix test test/lagrange/loop/hotfix_repair_test.exs` in packages/lagrange_loop; S1 to S3 red after 1.1 alone.

## 3. Mutation before requeue

- [ ] 3.1 After 2.1, write `coding-loop/FR-1975/S1` and `S2` first in the same file with an injected mutation runner returning fixture reports; red after 2.1 (the branch is queued without a run). Then call `mix gatehouse.mutate --base <red tree>` through the heavy-run queue from the hand-back (design D4) and send survivors back. Then MEASURE one real run on the check host over the diff of `016cd9acc1` against its parent and record its seconds in `docs/agents/measurements.md`. {tokens: 35000} {tier: standard}
  Fault-injection plan: queue when the report is missing; S2's survivor path is skipped and S1 still passes, so a third case with no report must refuse; that case fails.
  Oracle: S2 asserts the next input names the survivor's file, line and operator from the report, not a generic message.
  Verify: `mix test test/lagrange/loop/hotfix_repair_test.exs` in packages/lagrange_loop; the MEASURED row exists.

## 4. Gates

- [ ] 4.1 Run `openspec validate repair-a-red-hotfix-in-a-repair-lane --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0 for this change. {no-behavior: gate runs} {tokens: 5000} {tier: standard}
