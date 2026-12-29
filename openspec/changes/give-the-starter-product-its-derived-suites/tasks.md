## 1. The template

- [ ] 1.1 Extend `packages/lagrange_kernel/test/mix/tasks/lagrange_kernel_install_test.exs` first: the generated product holds `test/support/examples_product.ex`, `test/derived.lock` and a `config :lagrange_test_kit, LagrangeTestKit, product:` row in `config/test.exs`; red today. Then add them under `packages/lagrange_kernel/priv/templates/starter/`: `MyApp.ExamplesProduct` implements `Lagrange.Examples.Product` (tiered extension, so `Ops.Starter.public_only!` admits it; the platform's own `Lagrange.Platform.TestSupport.ExamplesProduct` is internal and may not be named), checks the database out with `MyApp.DataCase.setup_sandbox/1`, and builds an active tenant and its scope through `Lagrange.Tenancy` and `Lagrange.Scope` as `test/__app__/notes_test.exs` does. Its `:member` holds no platform rights; `:platform_admin` is the second actor kind. Update `packages/lagrange_kernel/test/golden/starter.golden` through its own update path, and say in the template's `README.md` that a new domain in `ash_domains` is tested with no test file, and that `derived: false` with a `reason:` turns it off. {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_kernel/priv/templates/starter/config/test.exs -- the config row is removed: the installer test fails on the missing row
  Oracle: a template without `test/derived.lock` passes the installer test for the module and fails every generated product on the missing lock file.
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/mix/tasks/lagrange_kernel_install_test.exs test/lagrange/platform_starter_output_test.exs`
- [ ] 1.2 Generate the product with `mix gatehouse.step starter`, write its lock with `MIX_ENV=test mix lagrange.examples.write` in `tmp/starter`, and copy the rows into the template with `MyApp` names. Prove `platform/FR-379/S1` and `S2` by that step: a check in `ops/lib/starter.ex` after `mix test` fails when the run mounted no derived suite of the generated domain, with its own fast test in `ops/test/starter_tiers_test.exs` on two sample outputs, one with and one without derived examples. A red cell of the generated note is a defect of the template or the kit: fix it, never skip it, since every new product would copy the skip. {after: 1.1} {tier: standard} {tokens: 45000}
  Fault-injection plan: packages/lagrange_kernel/priv/templates/starter/lib/__app__/notes/note.ex -- the tenant-owned extension is removed: the starter step fails naming the note
  Oracle: a starter check that reads only the exit code of `mix test` passes when the config row is lost and nothing is mounted.
  Verify: `mix gatehouse.step starter` and `cd ops && mix test test/starter_tiers_test.exs`

## 2. The message

- [ ] 2.1 Write `platform/FR-379/S3` first in a new `packages/lagrange_engine/test/lagrange/engine/test_glue_message_test.exs`: with no glue configured, `Lagrange.Engine.Test.Glue.impl/0` raises a message that names both the engine row and the `config :lagrange_test_kit, LagrangeTestKit, product:` row; red today because `packages/lagrange_engine/test_kit/lagrange/test_kit/glue.ex` names the engine's glue only. Then extend that message. {tier: mechanical} {tokens: 12000}
  Fault-injection plan: packages/lagrange_engine/test_kit/lagrange/test_kit/glue.ex -- the new half of the message is removed: S3 fails
  Oracle: a message that names a config key the kit does not read passes a loose match; assert the key `Mounted` takes.
  Verify: `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/test_glue_message_test.exs`

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate give-the-starter-product-its-derived-suites --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
