## 1. The hotfix verb (`coding-loop/FR-1621`)

- [ ] 1.1 Write `coding-loop/FR-1621/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hotfix_test.exs` over a temporary bare base, a base clone and a fake check-host command; all are red on the base (`land` has no `hotfix`). Then add `Gatehouse.OpenSpec.Land.hotfix/4`, the `hotfix` verb of `mix gatehouse.land`, the `hotfix` land-log row, the `land: [hotfix_tries:, hotfix_grants:]` keys and the requeue of held entries. {tokens: 80000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_hotfix_test.exs` green (run on the check host).
  Fault-injection: push with force (caught by S4: the conflict case must leave the base unchanged, and a moved base must refuse); revert on a red proof (caught by S2); count an exit 75 as red (caught by S3); requeue an entry red on a non-test step (caught by S5); accept an agent caller (caught by S4).
  Caught-by: `coding-loop/FR-1621/S1` to `S5`.
- [ ] 1.2 Open the `fixforward:NAME` and `hotfix_unproven:NAME` inbox items from the hotfix's land-log row in the train's tick (`packages/lagrange_loop/lib/lagrange/loop/train.ex`), with a test in `packages/lagrange_loop/test/lagrange/loop/train_hotfix_test.exs` that is red on the base. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_hotfix_test.exs` green (check host).
  Fault-injection: open the item twice on two ticks (caught by the test's second tick).
  Caught-by: `coding-loop/FR-1621/S2`, `S3`.

## 2. Static attribution (`coding-loop/FR-1622`)

- [ ] 2.1 Write `coding-loop/FR-1622/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_static_test.exs` over fixture train logs and entry diffs; S1 is red on the base. Then add the static plan to `Gatehouse.OpenSpec.Land.Split` and the `land: [static_steps:]` key. {tokens: 50000} {tier: standard}
  Verify: `mix test test/gatehouse/open_spec/land_static_test.exs` green (check host).
  Fault-injection: match a finding's path against the whole train diff instead of the entry's own (caught by S1); attribute when a test step is also red (caught by S3); pick the first of two holders (caught by S2).
  Caught-by: `coding-loop/FR-1622/S1`, `S2`, `S3`.

## 3. The bridge table (`coding-loop/FR-1629`)

- [ ] 3.1 Write `coding-loop/FR-1629/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_bridges_test.exs` over a fixture OpenSpec tree; both are red on the base. Then add `ops/bridges/trainq.tsv` with the rows of design.md's table, the `bridges` verb and the check row. {tokens: 40000} {tier: standard}
  Verify: `mix test test/gatehouse/open_spec/land_bridges_test.exs` green (check host); `mix gatehouse.land bridges` prints `retire: no` on the tip.
  Fault-injection: count a change with one ticked task of several as built (caught by S1); skip ids declared only in an archived spec (caught by S2's fixture with an archived id that must not be reported).
  Caught-by: `coding-loop/FR-1629/S1`, `S2`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate land-a-hotfix-through-the-land-queue-and-retire-the-train-bridge --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}

## 5. A hotfix keeps the train in flight (`coding-loop/FR-1647`)

- [ ] 5.1 First count, in the bridge's events.log (read only), the trains requeued within ten minutes of a `HOTFIX` row naming them, and the share whose merge with the hotfix is clean (`git merge-tree --write-tree`); keep both in the verify line. Then write `coding-loop/FR-1647/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hotfix_train_test.exs` over a temporary bare base and a fake check host that records each selection; both are red on the base, which requeues the train on a moved base. Then keep the train and rejudge the hotfix's selection on the merged tree (design D8). {tier: standard}
  Verify: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green on 178.
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` -- the rejudge runs the train's whole selection; S1 finds a test outside the hotfix's selection.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hotfix_train_test.exs` (`coding-loop/FR-1647/S1`).
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex` -- a conflicting merge is landed; S2 finds E1 on the base.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_hotfix_train_test.exs` (`coding-loop/FR-1647/S2`).
