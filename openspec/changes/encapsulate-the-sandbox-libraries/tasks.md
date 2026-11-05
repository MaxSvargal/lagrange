## 1. The platform's answers (`platform/FR-133`, `testing/FR-1030/S2`)

- [x] 1.1 Add `Lagrange.Hosting.container_runtime_available?/0`, `allowlist_refusal_message/1`, `rehearsal_placeholder/0`, the `sandbox_status` type and `Lagrange.Hosting.Egress.parse/1`; verify `platform/FR-133/S1`, `S2`, `S5` in `test/lagrange/hosting/product_questions_test.exs`; oracle: a dead runtime answers `false`, a refused entry is named in the sentence, the placeholder casts back under the key.
  Verified: `mix test test/lagrange/hosting/product_questions_test.exs` in `packages/lagrange_hosting`, 4 passed.
- [x] 1.2 Resolve `:beam`, `:gateway` and `:docker` in `Lagrange.Hosting.Registry`; verify `platform/FR-133/S3`; oracle: `:beam` with a configured socket is the gateway client.
  Verified: same file, S3, with `test/lagrange/hosting/mechanism_registry_test.exs` still green.
- [x] 1.3 Add the sandbox rows to `Lagrange.Hosting.Extension.config_keys/0` and the credential key row to `Lagrange.ModelAccess.Extension.config_keys/0`; verify `platform/FR-133/S6` in `test/lagrange/hosting/sandbox_settings_test.exs`; oracle: `Lagrange.Product.Runtime.config/2` over a stubbed environment yields the `:ex_sandbox` keyword Axonn's `runtime.exs` yields today, and a missing socket file leaves `socket_path` out.
  Verified: 4 passed. Fault-injected: `SandboxSettings.socket/1` accepting any `File.lstat/1` answer fails "a gateway socket that is not a socket is left out" (3/4 passed); restored.
- [x] 1.4 Add `Lagrange.ModelAccess.Cli.Launch.confine/3`; verify `platform/FR-133/S4` in `test/lagrange/model_access/cli/launch_confine_test.exs`; oracle: on this host the spec's `cd` is the directory and the program's prefix is readable, on a stubbed unenforceable part the error names it.
  Verified: 2 passed; the unenforceable part is a directory that does not exist, which `Confinement` refuses on every host.
- [x] 1.5 Add `Lagrange.Hosting.Test.Mechanism.sandbox/1` and set the test credential key in the kit's platform start; verify `testing/FR-1030/S2` in `test/lagrange/test_kit/mechanism_test.exs`; oracle: a sandbox built with `memory_limit_mb: 512` provisions and starts through the double and reports `:running`.
  Verified: `mechanism_test.exs` green. The key is a `suite/0` config row of `Lagrange.ModelAccess.Extension`, which the platform start applies as a default.
- [x] 1.6 `mix gatehouse.api --write` and `mix gatehouse.surface --write` for `lagrange_hosting` and `lagrange_model_access`; usage-rules mentions for each new export; CHANGELOG entries; verify `mix precommit` passes in both packages.
  Verified: snapshots rewritten; `sandbox_settings.ex` is named under `os_env_exempt`, since its parses run inside the product's runtime config; `mix precommit` at the commit.

## 2. The probe (`deployment/FR-232`)

- [x] 2.1 Add `Lagrange.Hosting.SandboxProbe` with `probe/1` and `run/0`; verify `deployment/FR-232/S2`, `S3`, `S4` in `test/lagrange/hosting/sandbox_probe_test.exs` with the kit double; oracle: a healthy double yields `{:ok, root}` and its storage directory is gone, a failing double yields the error and `run/0`'s report line, a configured socket picks the gateway client.
  Verified: 4 passed; `probe/2` takes the `:id` and `report/1` prints the line, so `run/0` is the only caller of `System.halt/1`.
- [x] 2.2 Point `product-probe@.service.j2` at `Lagrange.Hosting.SandboxProbe.run()`; verify `deployment/FR-232/S1` by rendering the template in the same test file; oracle: the rendered `ExecStart` names the platform module and not `lagrange_release_module`.
  Verified: S1 reads the template's `ExecStart` line; the line holds no Jinja expression beyond `lagrange_slot_bin`, so no render is needed.
- [x] 2.3 Deprecate `<Product>.Release.probe_sandbox/0` in `packages/lagrange_hosting/CHANGELOG.md` and update the `UPGRADING.md` row; verify by reading both.
  Verified: both read back.

## 3. The gate (`platform/FR-132`, `testing/FR-1030/S1`)

- [x] 3.1 Declare `lagrange_encapsulates` in the app env of `lagrange_hosting`, `lagrange_model_access` and `lagrange_browser`; verify `Application.spec(app, :env)[:lagrange_encapsulates]` in each package's test.
  Verified: `Application.get_env(app, :lagrange_encapsulates)` asserted in `product_questions_test.exs`, `launch_confine_test.exs` and `browser_sandbox_test.exs`. From `lagrange_hosting`'s own dependency tree the check's walk resolved `lagrange_browser` and `lagrange_model_access`, so a product's tree resolves all three.
- [x] 3.2 Add `LagrangeGen.Encapsulated` and `LagrangeGen.Encapsulated.Check`; verify `platform/FR-132/S1` to `S5` and `testing/FR-1030/S1` in `test/lagrange_gen/encapsulated_test.exs` over a product written into `tmp_dir`; oracle: a `lib` call, a `@behaviour` in a test and a config value each give one blocking finding with file, line, module and package; a string, comment and doc give none; an empty declaration gives none.
  Verified: 6 passed. Fault-injected (3.4): dropping `config/**/*.exs` from the walk fails "a module named in config as a key or a value is refused" (5/6 passed); restored. Run read-only over the products: Reelsberry 2 references in 2 files (`media/command.ex`, `config/runtime.exs`), Axonn 137 in 56 files (130 under `apps`, 7 in 3 config files).
- [x] 3.3 Add the step to `priv/base/.gatehouse.exs`, `mix lagrange_gen.install`'s template and the goldens, and `Lagrange.Product.Upgrade.gate_encapsulated/1` to the kernel upgrader; verify the golden tests and the upgrader test; oracle: a generated product's `precommit` lists the step once.
  Verified: the eight goldens re-recorded with the step in both gates; `generated_app_gates_test.exs`, `lagrange_gen_install_test.exs` and `templates_test.exs` green (24 passed); `upgrade_gate_encapsulated_test.exs` appends the entry once and leaves a product without `.gatehouse.exs` unchanged.
- [x] 3.4 Fault-inject once: make the walk skip `config/` and watch `S3` fail; record the lines under 3.2.
  Verified: recorded under 3.2.

## 4. The host tasks (`deployment/FR-233`)

- [x] 4.1 Add `packages/lagrange_host/priv/bin/gateway-switch.sh` from Axonn's branch and `mix host.gateway` over `LagrangeHost.Remote`; verify `deployment/FR-233/S1` in `test/host_gateway_test.exs` with a stubbed `systemctl` and sandbox-launch; oracle: a passing probe enables the unit and prints `relaunched N of M`, a failing probe disables it and writes `degraded`.
  Verified: 3 passed; fault-injected: dropping the `degraded` outcome write fails "a failing probe disables the unit and records degraded" alone (2/3), restored. The script's cgroup root, run root, unit, launch tool and relaunch window are `LAGRANGE_*` variables, so the test runs it against a temporary tree with `systemctl`, `id`, `flock` and the launch tool stubbed on `PATH`.
- [x] 4.2 Add `Lagrange.Hosting.SandboxProbe.capabilities/0` and `mix host.probe --capabilities`; verify `deployment/FR-233/S2` in `test/host_probe_capabilities_test.exs`; oracle: a missing gating capability prints `NO` on its row and exits 1.
  Verified: 5 passed in `sandbox_probe_test.exs`. The rows and the verdict are printed by `SandboxProbe.report_capabilities/1`, which `run_capabilities/0` evaluates on the host, so `S2` moved to `lagrange_hosting` (contract updated); fault-injected: a verdict of `:ok` with a missing gating capability fails `S2` alone (4/5), restored; `test/host_probe_capabilities_test.exs` covers the host script's refusal without a release and the serving-account exec, and the task's exit-status mapping.

## 5. The products, at their next pin (a later lane, from the mapping in `design.md`)

The Lagrange half is done; these stay open until each product takes the pin and the library takes its tests. Each needs that repository's suite, not this one's.

- [ ] 5.1 Axonn: apply the `lib`, `config`, ops and test mapping; delete `Axonn.Release.probe_sandbox/0`, `ops/host/deploy.sh --gateway` and `ops/host/probe.sh`; regenerate the host playbook; verify `mix precommit` with the new step and the Molecule `push_deploy` scenario.
- [ ] 5.2 Reelsberry: apply the mapping; verify `mix precommit` and `command_stage_test.exs`.
- [ ] 5.3 `ex_sandbox`: take the four library tests and the library asserts the mixed files shed; verify the library's suite.
- [ ] 5.4 Remove the deprecation note once both products have dropped `probe_sandbox/0`.
