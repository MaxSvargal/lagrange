## 1. The report is always on

- [x] 1.1 Register the kit's coverage formatter in `LagrangeTestKit.start_exunit` (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex`) whenever `Lagrange.Examples.Formatter` is loaded, and make the formatter print, per domain suite, the actions it could not build, the actions skipped with their reasons and the declared outcomes no example covers, then the domains the mount leaves out with the config's `reason:`. Write a kit test that starts a suite and reads the printed report. {tokens: 60000}
  Verify: the kit test, and each mounted package's run prints the report.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- `start_exunit` registered the CLI formatter alone, without `++ coverage_formatter()`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs:171 -- "every mounted run prints what its derived suites could not check, per domain"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/coverage.ex -- `uncovered_outcomes/3` iterated no outcome, so the report's outcome rows stayed empty
  Caught-by: packages/lagrange_resource/test/lagrange/examples/unchecked_test.exs:189 -- "the run's report prints per domain what the suite could not check"

## 2. Unchecked is red unless recorded

- [x] 2.1 Give every `Lagrange.Examples.Domain` suite a coverage test module whose test fails naming each action the kit cannot build and no `skip:` names with a reason (finding F7 of kit-verify-1201). {tokens: 40000}
  Verify: a fixture suite with an unbuildable action fails its coverage test; the same suite with a skip for that action passes it.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex -- `assert_built!/1` matched `case []` in place of `case Enum.uniq(unbuildable)`, so an unbuilt action passed
  Caught-by: packages/lagrange_resource/test/lagrange/examples/unchecked_test.exs:144 -- "an action the kit cannot build fails the suite until a skip names it"
- [x] 2.2 `outcomes` no longer hides an action: an action with declared outcomes stays its written companions' (`verification/FR-059`, a written companion takes precedence, so no subject key is held twice), and the coverage module's second test fails naming each declared outcome that no loaded companion example covers, unless a skip names the action, or the outcome as `{resource, action, {:outcome, outcome}}`, with a reason (finding F8). A skip key naming an outcome the action does not declare raises at load. {tokens: 40000}
  Verify: a fixture suite whose action declares an outcome nothing covers fails; a companion example covering it, or a skip, makes it pass.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/coverage.ex -- `outcome <- outcomes` became `outcome <- []`, so no declared outcome was ever uncovered
  Caught-by: packages/lagrange_resource/test/lagrange/examples/unchecked_test.exs:157 -- "an action with declared outcomes and no companion fails the suite, naming the outcome"
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/credential.ex -- planted F8: `Lagrange.Resource.Verification` and `outcomes(:register, [:ok, {:invalid, :provider}])` with no companion (reverted)
  Caught-by: the mounted `Lagrange.ModelAccess.Unchecked` test "every declared outcome is covered, or skipped with a reason" (both outcomes named) and the mounted lock (the register keys left the suite); the Laws stay green
- [x] 2.3 A mounted suite without a lock file fails: the mount passes `lock: "test/derived.lock"` unless the config names one, and `Lagrange.Examples.Lock` reports a missing file as a failure instead of reading no rows, unless the run writes the lock. Write the lock of each package with a mount. {tokens: 30000}
  Verify: a lock test over a missing path fails naming the path; each package's mounted run passes with its written lock.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/lock.ex -- `not File.regular?(path)` became `false`, so a missing lock read no rows and passed
  Caught-by: packages/lagrange_resource/test/lagrange/examples/derived_lock_test.exs:144 -- "a lock path with no file fails naming the path, until the run writes it"; packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs:187 -- "a mounted suite with no lock file fails, naming the path"

## 3. Every mounted suite derives references and arguments

- [x] 3.1 The mount's default `derive:` adds `:references` and `:without_argument` (findings F4, F5 and 6); billing's and kernel's hand domain suites name them too. Each newly red example becomes a product fix when small, else a skip with a reason naming the finding. {tokens: 60000}
  Verify: `mount!/1` with no `derive:` passes all five refusals to the domain suite; each package with a mount runs green with them.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex -- `@derived_kinds` back to `[:constraints, :identities, :read_back]`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/mounted_options_test.exs:59 -- "with no derive: or lock: the domain suite derives all five kinds and holds test/derived.lock"
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/without_argument.ex -- the read without one optional argument ran with `input = %{}`, dropping the read's other required arguments (kernel's `ExportRun.latest` failed on `tenant_id`)
  Caught-by: packages/lagrange_resource/test/lagrange/examples/without_argument_test.exs:290 -- "a read left without one optional argument keeps its other required arguments"
- [x] 3.2 Billing's hand domain suite derives `:read_back` (finding F3), once the custom-change fix of lane kit-1201c is on the base. {tokens: 20000}
  Verify: `cd packages/lagrange_billing && mix test` green with read_back on; F3 (`CreditPurchase.open` rounding `:rate`) red.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_purchase.ex -- `:open` rounds `:rate` (F3); also `:read_back` dropped from the suite's `derive:`
  Caught-by: packages/lagrange_billing/test/lagrange/billing/derived_examples_test.exs -- "Lagrange.Billing.CreditPurchase.open read_back" (`:rate: input 0.5, read 1`, 175/176); with read_back dropped, the lock test "derived keys hold the lock" names the 13 read_back keys

## 4. Laws red for the right reason

- [x] 4.1 Find why `lagrange_model_access`'s mounted Laws fail on `Tenant.provision` ("created_by_id could not be counted") and on database ownership when a planted outcomes fault drops an action (finding 9), and fix it or name it with a skip and its reason. {tokens: 40000}
  Verify: the Laws of `lagrange_model_access` pass on the base, and the planted F8 fault fails the coverage test, not the Laws.
  Cause: the mount put the Laws in their own `ExUnit.Case` module with no database checkout, so a law whose kit seeds a tenant (`Tenant.provision`) ran on a connection no process owned; "created_by_id could not be counted" was that ownership error. Fix: `LagrangeTestKit.Mounted` adds the product's sandbox setup after `use LagrangeTestKit.Laws`.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex -- the Laws module mounted without `case_setup/2`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs:214 -- "the mounted laws check the test's database out through the product"; with planted F8, model_access's Laws `transition_refusals`, `outcome_property` and `round_trip` failed on `DBConnection.OwnershipError` before the fix and pass after it

## 5. Every package with a mount runs green

- [x] 5.1 Run each package with a mount (`lagrange_billing`, `lagrange_kernel`, `lagrange_model_access`, `lagrange_observability`, `lagrange_engine`, `lagrange_hosting`, `lagrange_storage`); each newly red line becomes a small product fix or a skip with a reason. List them under this task. {tokens: 60000}
  Verify: each package's `mix test` green, plain and under the lane env.
  Ran 2026-12-01, `--seed 1`, plain and under `LAGRANGE_GATE=precommit LAGRANGE_TEST_KIT_MOUNT=0 MIX_TEST_PARTITION=x`; all green. New red lines and what became of each:
  - `lagrange_kernel`: `ExportRun.latest` `without_argument/trigger` read without its required `tenant_id`; fixed in the kit (`Lagrange.Examples.WithoutArgument` keeps the other required arguments). Lock +1 row.
  - `lagrange_billing`: `Subscription` `request_plan_change`, `request_cancel`, `request_credit` (generic actions through `RequestAtProvider`) and `CreditPack` `seed`, `read`, `update` (`match:` on `:key`, which the generator ignores) skipped with reasons in `derived_examples_test.exs`. Lock +85 rows.
  - `lagrange_model_access`: `MediaJob.poll_overdue` (generic action of the `:poll` schedule) skipped in `config/test.exs`; `test/derived.lock` written.
  - `lagrange_observability`: `Rollup.prune_expired` (generic action of the `:prune` schedule) skipped; `StateEvent` `append`, `history`, `since` left out of the matrix (it forbids every caller and has no read, red since 629aa1c562 on the base); `test/derived.lock` written.
  - `lagrange_hosting`: `ApplicationSecret` `read`, `for_project`, `remove`, `for_install`, `ApplicationSetting` `read`, `for_project`, `put`, `ApplicationSettingChange.record` (`match:` on `:name`) and `Beam.GatewaySample` and `Beam.SandboxSample` `prune_expired` skipped with reasons in `domain_test.exs`.
  - `lagrange_engine`, `lagrange_storage`: no new red line (their one domain stays out of the mount, with its reason).
  Fault-injection: packages/lagrange_hosting/test/lagrange/hosting/domain_test.exs -- the ten new skips absent, as on the base
  Caught-by: `Lagrange.Hosting.DomainTest.Unchecked` -- "every action is built, or skipped with a reason" named all ten actions and each reason the kit gave
- [x] 5.2 The `Unchecked` and `Lock` tests carry `derived:` (the domain's name), so `mix test --only derived` and the mount-on lane (`--exclude test --include derived`) run them; before, only a full `mix test` did (findings F7 and F8 of kit-verify2-1201). {tokens: 20000}
  Verify: `lagrange_model_access` with planted F7 and F8, `--seed 1`, plain `--only derived` and the mount-on lane (`LAGRANGE_GATE=precommit MIX_TEST_PARTITION=x`, base the tree without the fault).
  Ran 2026-12-01: F7 (a generic action that raises) red in both, `Unchecked` "every action is built" names `Credential.planted_ping` (39/40); F8 (`outcomes(:register, [:ok])`, no companion) red in both, `Unchecked` "every declared outcome is covered" and `Lock` "derived keys hold the lock" (42/44). Before: both missed in both modes.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex -- the `Unchecked` and `Lock` tests tagged only `subject`, as on the base
  Caught-by: packages/lagrange_resource/test/lagrange/examples/unchecked_test.exs:189 -- "the Unchecked and Lock tests carry the derived tag, so `--only derived` runs them"
- [x] 5.3 A seeded row's string identity value draws its length and alphabet from the seed within the attribute's constraints (a `match:` constraint keeps the named shape), and the generated base runs in a process seeded from the run seed and the companion, so one seed gives the same draws in every test order (findings F11 and the `rotate` draw of kit-verify2-1201; `verification/FR-9112`, completing `54eb36ca99`). {tokens: 30000}
  Verify: `lagrange_model_access` with planted F11 (`rotate` refuses an odd-length provider), plain `--only derived` seeds 1 to 6 and the mount-on lane seeds 1 and 4; same-seed draws through a probe on `rotate`, two seed-1 runs.
  Ran 2026-12-01: F11 red at every seed, plain seeds 1 to 6 (34 to 37 of 40, `rotate generated` "got {:invalid, :secret} ... planted") and the mount-on lane seeds 1 and 4; before: missed at seeds 1 to 6 (every provider was `provider-` plus 9 digits). Same seed: 112 of 112 `rotate` draws identical across two seed-1 runs, seed 2 differs; before 226 of 227. `lagrange_resource`, and `--only derived` of billing (176), kernel (43), model_access (40), observability (11) and hosting (129), green.
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/given.ex -- `unique/2` returned the fixed `name-NNN` shape for every string, as on the base
  Caught-by: packages/lagrange_resource/test/lagrange/examples/unique_draws_test.exs -- "a string identity value varies its length and alphabet with the seed, within its constraints" (one byte-size parity only)
  Fault-injection: packages/lagrange_resource/test_kit/lagrange/test_kit/examples/generated.ex -- the base Task ran without `seed!/1`, as on the base
  Caught-by: packages/lagrange_resource/test/lagrange/examples/seeded_base_test.exs -- "the generated base draws the same row whichever test asks for it first" (`"8dK761018026"` vs `"<k|sK+519752894"`)
- [x] 5.4 `LAGRANGE_TEST_KIT_MOUNT=0` holds only on a run that names test files (the lanes `Gatehouse.Tests.Lanes.recorded/2` gives it to); on any other run the kit mounts the derived suites and prints that it ignored the switch. A run with the switch held that selects `--only derived` and runs no test prints the cause (item 2 of kit-verify2-1201: the lane env set by hand gave `lagrange_model_access` a 0-test exit with no reason). {tokens: 20000}
  Verify: `lagrange_model_access` under `LAGRANGE_GATE=precommit LAGRANGE_TEST_KIT_MOUNT=0 MIX_TEST_PARTITION=x`, `mix test --only derived --seed 1`.
  Ran 2026-12-01: 40 passed with the "is ignored" line; before: 0 tests, exit 1, no cause.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- `mount?/0` honoured the switch whatever the run named, as on the base
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs -- "LAGRANGE_TEST_KIT_MOUNT=0 on a run that names no test file mounts anyway and says so" (no mounted test) and "a run with the mount off that selects only derived tests and runs none names the switch" (no cause printed)

- [x] 5.5 `Subscription.renew` and the upgrade check `ChangePlan.paid?/2` get example tables whose numbers come from the billing spec, not from the code: `billing/FR-006` (past due on its plan, retries one day and three days later, the last attempt when the grace period ends seven days after the renewed period began, the provider's link instead of a retry, paid terms ending only with the grace period, the next attempt scheduled), `billing/FR-004` (a period charged once whichever attempt paid, an answer applied once), `billing/FR-029` (the next period from the old end, a cancellation at the period's end) and `billing/FR-003` (the plan moves only by its paid charge). Finding: the mutants of these two modules mostly survived both the derived suites and the hand-written tests (item 4 of kit-verify2-1201). {tokens: 40000}
  Verify: `lagrange_billing`, `mix test test/lagrange/billing/renewal_answers_test.exs test/lagrange/billing/plan_change_paid_test.exs --seed 1..3`, and the mutation script over `changes/renew.ex` and `changes/change_plan.ex`.
  Ran 2026-12-01: 37 passed on seeds 1 to 3. Mutants killed by either set, before -> after: `renew.ex` 16/50 -> 47/50, `change_plan.ex` 10/23 -> 20/23, of them `paid?/2` 4/14 -> 13/14. Survivors left: an Oban insert error turned into success (no test can fail the insert), the `"sub-"` key prefix and the attempt reset to 1 after a paid renewal (no number in the spec, asked in the hand-back), and in `change_plan.ex` the `authorize?:` flags and the `set_tenant` stage (equivalent under the test's single tenant).
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/changes/renew.ex -- `charge/1` without its `Ash.Query.sort`, so the current attempt's decline can win over an earlier attempt's payment of the same period
  Caught-by: packages/lagrange_billing/test/lagrange/billing/renewal_answers_test.exs -- "an earlier attempt's paid charge settles the period over the current attempt's decline" (seeds 1 to 3)
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/changes/change_plan.ex -- `paid?/2` filter `kind == :plan_change` turned to `!=`
  Caught-by: packages/lagrange_billing/test/lagrange/billing/plan_change_paid_test.exs -- "an upgrade: its paid charge moves the plan" and "an upgrade: a paid renewal charge of the period leaves the plan"

## 6. Gates

- [x] 6.1 Run `mix precommit`, `mix openspec.check` and `openspec validate report-what-the-kit-could-not-check --strict`. {no-behavior: gate runs}
  Verify: each passes.
  Ran 2026-12-01 on 104e9615b8: `mix precommit` green (tree 555023b61c81); `mix openspec.check` green; `openspec validate report-what-the-kit-could-not-check --strict` valid.
