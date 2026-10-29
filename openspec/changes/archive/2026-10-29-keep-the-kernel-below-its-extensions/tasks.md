## 1. Invert the kernel's references

- [x] 1.1 Each extension package declares `lagrange_extensions: [always: [...], default: [...]]` in its application env, and `Lagrange.Platform.Config.installed_extensions/1`, `default_extensions/0` and `jobs/0` read that instead of naming modules. Verify: FR-067 passes with no new allowlist row; `platform/FR-072/S11`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_config.ex -- added `def engine, do: Lagrange.Engine.Kernel`
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs:33 -- every module a package's lib names is its own, a production dependency's or a guarded optional one's
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_application.ex -- `contributors/0` dropped `installed_extensions(:always)`
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/extension_contract_test.exs:210 -- the installed packages' application env names the default set and the unregistered layers
  - Decided 2026-10-29: discovery goes through the OTP application env, sorted by application name. A list of atoms in the kernel still names the packages, which FR-067 resolves, and a protocol registry needs consolidation, which a single package's `mix test` does not run.
  - Decided 2026-10-29: the default order becomes billing, model access, storage, since it follows the application sort. Queue and capability checks are set-based. `extension_install_test` and the FR-072 S6 test assert the new order.
- [x] 1.2 Add the optional `boot/0` and `running/0` callbacks, and pass `oban:` to `children/1`. `Lagrange.Engine.Kernel` takes on tracing, the flow-queue check, the resume of interrupted steps and the drain's stages; the new `Lagrange.Observability.Kernel` takes the observability supervisor. Verify: the boot-and-running test; the kernel-prefix observability test.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_application.ex -- the drain's `stages:` returned `[]`
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/extension_contract_test.exs:220 -- an extension's boot runs after the checks pass, and its running stages hold the drain
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_application.ex -- `Lagrange.Platform.Kernel` placed before the `always:` layers
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/extension_contract_test.exs:274 -- the kernel prefix starts observability once, and a second start is ignored
  - Decided 2026-10-29: the `always:` layers start before `Lagrange.Platform.Kernel`, so observability still starts before the platform supervisor. The engine now starts before the platform supervisor too; neither calls the other at start.
  - Decided 2026-10-29: the engine's checks are named `Lagrange.Engine.Kernel.delegated_cli` and `Lagrange.Engine.Kernel.stop_grace`. Every extension's check gets its module's name, so it cannot collide with another extension's check of the same name.
- [x] 1.3 Storage runs `Repository.Guard` as a boot check instead of as the kernel's first child. Verify: `platform/FR-068/S5`.
  Fault-injection: packages/lagrange_storage/lib/lagrange/storage/extension.ex -- the `repository_guard` check skipped `verify_at_boot!/0`
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/boot_check_test.exs:76 -- the guard runs as a boot check, and a product's own guard child still starts

## 2. Move the kernel's keys

- [x] 2.1 The kernel's keys, resources, mailer and AshAuthentication supervisor move to `:lagrange_kernel`, along with every package's config and tests, the starter templates and the docs. Verify: kernel, model access, hosting, billing, storage, observability, web kit, admin kit, platform and host suites pass.
  - Decided 2026-10-29: billing's resources keep `otp_app :lagrange_platform`, and the migration app lists keep their atoms. Both are the compatibility package's concern and stay out of this change.
  - Decided 2026-10-29: the compatibility tests `extension_layers_test` (its `layers_test_repo` part), `moved_config_test` and `extension_upgrade_test` keep `:lagrange_platform`, because they test the old app.
- [x] 2.2 For one pin, `Lagrange.Config.fetch_env/2` reads a kernel key under `:lagrange_platform` when it is unset under `:lagrange_kernel`, merging two keyword lists. `adopt_platform_keys/0` copies those keys into the kernel's env at boot, and the `moved_keys` check warns once. Each function is deprecated and is removed after 2026-12-31. Verify: `platform/FR-068/S6`; the deprecations gate.
  Fault-injection: packages/lagrange_resource/lib/lagrange/config.ex -- `fetch_env/2` skipped `platform_fallback/2`
  Caught-by: packages/lagrange_model_access/test/mix/tasks/lagrange_doctor_test.exs:52 -- a key still under :lagrange_platform is read and warned about once
  - Decided 2026-10-29: the fallback lives in `Lagrange.Config`, so the 150 or so readers stay unchanged, rather than each reader calling `moved_env/3`. There is no Igniter upgrade step: the fallback covers the pin, and a product's config change is two lines.
  - Decided 2026-10-29: hosting's `HostRequest` reads the PubSub name at compile time, from `:lagrange_kernel` and then `:lagrange_platform`.

## 3. Options ceiling

- [x] 3.1 The `passkey` strategy drops `sign_in_action_name` and `user_verification`. The transformer fixes the action name and derives verification from `relying_party`. Verify: `Gatehouse.PackageSurface.options("../packages/lagrange_kernel")` counts 16; the passkey suites pass.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/passkeys/strategy/transformer.ex -- `:admin` derived `:preferred`
  Caught-by: packages/lagrange_kernel/test/lagrange/operators/passkey_test.exs:67 -- an assertion refused before it is verified counts against nobody
  - Decided 2026-10-29: the product DSL's `extensions` `options:` stays, since `Lagrange.Hosting.Product` reads the port from it. The two passkey options went because every strategy set them to the value now derived.

## 4. Record and gates

- [x] 4.1 Add CHANGELOG Breaking and Deprecated entries for kernel, resource, engine, observability, storage, billing, model access, web kit, admin kit and hosting. Verify: each names its keys, callbacks and removed options.
- [x] 4.2 Run the starter check, `mix precommit`, `mix openspec.check` and `openspec validate --changes`. Verify: each exits 0.
  - Decided 2026-10-29: the engine functions only `Lagrange.Engine.Kernel` calls now (`Resume.interrupted`, `Runner.verify_queues!`, `Guard.verify_at_boot!`, `Runtime.verify_stop_grace!`, `StageRunner.running/1`, `Tracing.setup/0`) take `@doc false` and are listed under the engine's Breaking entry.
  - Decided 2026-10-29: `ops` codegen checks a package against its own `ash_domains` less the other codegen packages' domains, because `config :lagrange_kernel, ash_domains:` is now the product-wide list that the platform package widens with billing and storage.
