## 1. Policy and identity

- [x] 1.1 Write `coding-loop/FR-365/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_policy_test.exs` with fixture policy files, a recorded verb runner and a temp decision log; S1 is red on the base, where no steward exists. Then add the policy reader, the runner check of design D1 and D2 and the audit rows of D7. Verify S1 to S3. Oracle: checking the policy after the verb runs fails S2; treating a parse error as an empty allow list that falls through to defaults fails S3.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_policy_test.exs` (6 tests, S1 to S3 green; S1 was red on the base, where `Lagrange.Loop.Steward` is undefined).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the converge verb ran right after its check, before the changed roles were compared with the entry's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_policy_test.exs:64 -- "a converge whose check also changes the firewall role is escalated, not run"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- a policy that does not read became an empty allow list, with no escalation
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_policy_test.exs:113 -- "a policy with a syntax error allows nothing and the digest names the file and the error"
- [x] 1.2 After 1.1, write `coding-loop/FR-366/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_identity_test.exs`, and `coding-loop/FR-366/S2` in `packages/lagrange_host/test/loop_host_steward_test.exs` over the rendered role; S1 is red on the base. Then add the author check and the `Acted-By: steward` mark. Verify both. Oracle: checking only the last commit's mark lets a lane with one steward commit land in S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_identity_test.exs` (4 tests, S1 green; S1 was red on the base, where the lane landed). S2 is not written in this lane: it lists the files of the `lagrange-steward` account, which task 1.3 adds to the role, and this lane does not do 1.3; it belongs with 1.3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/authorship.ex -- the land range read only the last commit (`git log -1 BASE..BRANCH`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_identity_test.exs:36 -- "a green fix lane with one steward commit before the last is not landed and is listed"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/authorship.ex -- the branches of sessions the steward started were not compared
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_identity_test.exs:53 -- "a branch a session the steward started is not landed, though no commit is marked"
- [x] 1.3 After 1.2, add the `lagrange-steward` account, sudoers lines and unit to the `loop_host` role (design D3), with no production key. Verify the role's Molecule scenario and `mix host.converge --check` on staging. {no-behavior: role configuration graded by its scenario}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_steward_test.exs --include local_play` (3 tests; `coding-loop/FR-366/S2` over the rendered `steward.yml`). The role has no Molecule scenario; the local play is its scenario. `mix host.converge --check` on staging is a host run, not done in this lane; the steward is off until the inventory sets `lagrange_steward_enabled`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml -- the environment check did not compare against `lagrange_production_hosts`
  Caught-by: packages/lagrange_host/test/loop_host_steward_test.exs:131 -- "an environment naming a production host is refused"
- [x] 1.4 After 1.3, prepare the checkout the steward's service names as its WorkingDirectory (design D3): the role clones the host's Lagrange mirror at main into `lagrange_steward_checkout` as the steward, keeps it on main by a fast-forward each converge, fetches and compiles its dependencies as the steward only when mix.lock or HEAD changed (a failed setup is named and leaves no stamp), and gives the pass the loop's database as the steward's own peer-authenticated login role with row access. On dev1 on 2026-11-16 the first timer pass failed with status=200/CHDIR. {no-behavior: role configuration graded by its local play}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_steward_test.exs --include local_play` (8 tests; the 5 new ones were red on the base, where no task made the checkout and the environment named no database). The database role and grants run only with `lagrange_steward_create_account` and are not exercised by the local play.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml -- the setup ran on every converge, not only when mix.lock or HEAD changed
  Caught-by: packages/lagrange_host/test/loop_host_steward_test.exs:156 -- "the checkout the service's WorkingDirectory names is a clone of the mirror's main, compiled once, and a second converge changes nothing"

## 2. Budget, kill switch, digest

- [x] 2.1 After 1.1, write `coding-loop/FR-367/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_budget_test.exs` with an injected clock and spend; S1 is red on the base. Then add the caps, timeout, thrash stop and `pause --steward` of design D5 and D6. Verify S1 to S3. Oracle: reading the pause only at start misses S2's second action; counting thrash across triggers stops unrelated work in S3's control case.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_budget_test.exs` (7 tests, S1 to S3 green; S1 was red on the base, where the ask was answered at the cap).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the hold `steward` was read only at the start of a pass, not before each action
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_budget_test.exs:72 -- "a pause placed after the pass began stops both queued actions, and status names who"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex -- tries were counted per policy entry across triggers, with no reset on a new row
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_budget_test.exs:102 -- "a fourth rerun of the same failed step with no new row is stopped and escalated"
- [x] 2.2 After 2.1, write `coding-loop/FR-368/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_digest_test.exs`; S1 is red on the base. Then add the deny list of design D4 and the digest of D8. Verify S1 and S2. Oracle: a deny list read from the policy lets S1 approve; a digest keyed per event makes five items in S2.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_digest_test.exs` (6 tests, S1 and S2 green; S1 was red on the base, where the product draft was approved). The example policy ships at `packages/lagrange_loop/priv/steward.example.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- the deny list applied only when the policy carries a `deny` key
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_digest_test.exs:38 -- "a draft that changes a product screen is not approved under an approve-all policy"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/digest.ex -- the digest item was keyed by the day and the event, not the day alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_digest_test.exs:113 -- "five escalations within an hour are one digest item with five entries and one alert"

## 3. Metrics and shadow run

- [x] 3.1 After 2.2, write `coding-loop/FR-369/S1` first in `packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs` beside the `coding-loop/FR-275` tests; S1 is red on the base. Then add the three figures of design D9. Verify S1 and the FR-275 scenarios. Oracle: counting idle minutes while a rerun is queued gives more than 40 in S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/metrics_steward_test.exs test/lagrange/loop/loop_metrics_test.exs` (9 tests; S1 was red on the base, where `Status.metrics/4` is undefined). The figures are merged in `Status.metrics/4`, which `metrics` prints; `health_metrics/3` keeps its FR-275 shape.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/metrics.ex -- a rerun queued by its `classified` row was not a busy window (55 idle minutes)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs:127 -- "a day's asks, red idle minutes and untouched share"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/metrics.ex -- an `answered` event the steward's own result row accounts for counted as a person's touch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/metrics_steward_test.exs:134 -- "a day's asks, red idle minutes and untouched share"
- [x] 3.2 After 3.1, run the steward in shadow on staging for seven days and record under this task the actions it would have taken, the escalations and the untouched share, `MEASURED <date>`. {no-behavior: a measurement} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate steward-the-loop-host-by-a-written-policy --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 5. Amendment 2026-11-14: wakes

- [x] 5.1 After 2.2, write `coding-loop/FR-439/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/chain_waiter_test.exs` with a stubbed verdict stream, rule table and policy; S1 is red on the base, where no waiter exists. Then add the chain waiter of design D10. Verify S1 to S4. Oracle: a waiter that wakes on every green batch makes three wakes in S1; one per batch makes two waiters in S4.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/chain_waiter_test.exs` (5 tests, S1 to S4 green; S1 was red on the base, where `Lagrange.Loop.Steward.ChainWaiter` is undefined). The rule table of `act-on-every-red-verdict-at-once` is the `:rules` option; until that change lands the default handles nothing, so every red wakes (an escalation, not a call).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/chain_waiter.ex -- every green batch woke the orchestrator, not only the chain's last
  Caught-by: packages/lagrange_loop/test/lagrange/loop/chain_waiter_test.exs:81 -- "a chain of three batches wakes once, when the third goes green"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/chain_waiter.ex -- a joined batch opened a waiter of its own
  Caught-by: packages/lagrange_loop/test/lagrange/loop/chain_waiter_test.exs:144 -- "a batch added to a chain joins its waiter"
- [x] 5.2 After 3.1, write `coding-loop/FR-369/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/metrics_wakes_test.exs` beside the other `coding-loop/FR-275` tests; S2 is red on the base. Then add the wake figures and the weekly item of design D11. Verify S2, S3 and the FR-275 scenarios. Oracle: counting every turn as a wake gives 4 in S2; comparing against the best earlier week instead of the week before fails S3.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/metrics_wakes_test.exs test/lagrange/loop/loop_metrics_test.exs` (11 tests; S2 was red on the base, where no wake figures existed). The orchestrator sessions and the floors are the policy's `wakes:` key; `metrics --weeks N` prints the weeks. With two weeks the best earlier week is the week before, so the second oracle is caught by a three-week case beside S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/wakes.ex -- every turn of the orchestrator session counted as a wake (4 in S2)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/metrics_wakes_test.exs:55 -- "a day's wakes and their cost leave the person's turn out"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/wakes.ex -- the change was taken against the best earlier week, not the week before
  Caught-by: packages/lagrange_loop/test/lagrange/loop/metrics_wakes_test.exs:123 -- "the change is against the week before, not the best earlier one"
- [x] 5.3 {no-behavior: measurement} After 5.2 has run for seven days, record the first week's wakes per day and tokens per wake as `MEASURED <date>` in `docs/agents/measurements.md` and here, and set the first floor in the policy from it. {no-behavior: moved to verify-finished-changes-on-their-hosts}
