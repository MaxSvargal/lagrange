## 1. Grader

- [x] 1.1 Port the claims, vocabulary, creep and exit grade into `Gatehouse.OpenSpec.AshVerify` with fixture resources in place of Axonn's; verify `verification/FR-1078/S1` to `S4`; oracle: the ported claims tests grade the same keys Axonn's do.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `code/2` gave exit 2 for creep only when there was no remaining work
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_test.exs -- "scope creep outranks remaining work"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `code/2` ignored `--strict` with no baseline
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_test.exs -- "--strict with no baseline is exit 2"
- [x] 1.2 Answer `requires:` by the package's probes and the product's, and make a name with no probe exit 3 under `unknown_capabilities`; verify `verification/FR-1079/S1` and `S2`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `unknown_capabilities` dropped from the exit 3 keys
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_test.exs -- "a name no probe answers for is exit 3 and named unknown"

## 2. Settings

- [x] 2.1 Read `openspec: [ash_verify: [domains:, app:, capabilities:, solo_task:, parallel:]]` in `settings/1` only, defaulting to the `ash_codegen:` domains and the root; verify `verification/FR-1077/S1` and `S2`; oracle: a fixture domain's facts grade a contract written from its DSL to exit 0.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- the product's probes replaced the defaults instead of merging over them
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_settings_test.exs -- "the product's keys are used and its probes merge over the defaults"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- a `domains:` MFA answered `[]` instead of being applied
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_settings_test.exs -- "the product's keys are used and its probes merge over the defaults"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/scenarios.ex -- the `app:` setting ignored for a scenario naming none
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_scenarios_test.exs -- "an app is found under the trees and runs in its own dir with the root's deps"

## 3. Scenarios

- [x] 3.1 Run each scenario's tagged tests inside the change, narrowing an unclear grouped run, and refuse a path outside the change; verify `verification/FR-1080/S1` and `S2`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/scenarios.ex -- the outside-the-change check always passed
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_scenarios_test.exs -- "a test path outside the change is ungradeable and never run"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/scenarios.ex -- a summary with no executed test graded passed
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_scenarios_test.exs -- "a scenario no test carries the tag of is ungradeable, not passed"
- [x] 3.2 Re-run a scenario that failed in a group alone, through `Solo` when `solo_task:` names a task; verify `verification/FR-1080/S3`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify/scenarios.ex -- `--isolate all` re-ran nothing
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_scenarios_test.exs -- "a scenario that fails only beside the others is passed and listed"
- [x] 3.3 Add a test of `LagrangeTestKit.ScenarioReport`'s rows, summary and escaping; verify `mix test` in `lagrange_test_kit` for that file.

## 4. Template and handoff

- [x] 4.1 Make the `lagrange` contract template and schema say what the task grades: `policies` and `default` are graded, no escape-hatch flagging or `opaque`, and capability names come from probes; verify by reading both against `Vocabulary.graded/0`.
- [ ] 4.2 Axonn: take the pin and delete `apps/axonn/dev/mix_tasks/openspec.ash.verify.ex`, `apps/axonn/test/mix/tasks/openspec_ash_verify_test.exs` and `openspec_ash_verify_solo_test.exs`; cut `apps/axonn/test/mix_tasks/openspec.ash.verify.solo.ex` to starting and stopping `Container` around `Gatehouse.OpenSpec.AshVerify.Solo.run(argv, server_env)`; merge `trees: ["apps", "packages"]` (if not already set) and `ash_verify: [domains: {Lagrange.Config, :ash_domains, [:axonn]}, app: "axonn", capabilities: %{"playwright" => {System, :get_env, ["AXONN_REQUIRE_BROWSER"]}, "integration_cli" => {System, :get_env, ["AXONN_INTEGRATION_CLI"]}, "production-host" => {File, :regular?, ["/etc/axonn/production-host"]}}, solo_task: "openspec.ash.verify.solo", parallel: System.get_env("AXONN_DB_HOST", "") == ""]` into the `openspec:` section of `.gatehouse.exs`; add the root alias `"openspec.ash.verify": ["gatehouse.openspec.ash_verify"]` where its CI, hooks or docs call the old name; drop the deleted tests' rows from `apps/axonn/prose.ceiling`; verify `mix gatehouse.openspec.ash_verify <an open change> --format json` gives the `exit_code` Axonn's `mix openspec.ash.verify` gave before, and `mix prepush` in Axonn.

## 5. Gates

- [x] 5.1 Run `openspec validate move-the-ash-contract-verifier-into-the-framework --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`.
