## 1. Ship the double

- [x] 1.1 Ship `Lagrange.Hosting.Test.Mechanism` in `packages/lagrange_hosting/lib/lagrange/test_kit/mechanism.ex` (test env only): an `ExSandbox.Mechanism` whose state is an Agent the test starts under `start_supervised!/1` and finds through `LagrangeTestKit.Config.with_config/2`, so the test and its callers see it and no other test does. `install/2`, `installed?/0`, `calls/0`, `calls/1`, `last/1`, `fail_next/2`, `heal/0`, `status_of/1`, `set_status/2`. Verify: tests keyed `testing/FR-311/S1`-`S3` in `packages/lagrange_hosting/test/lagrange/test_kit/mechanism_test.exs`; oracle: the status after each step and the recorded call list.
  - Decided 2026-10-30: modes are `:healthy`, `:failing` (every call fails until `heal/0`) and `:healing` (each callback fails once per sandbox, then succeeds); `fail_next/2` fails one call in any mode. No per-callback latency or capability options: no caller needs them.
  - Decided 2026-10-30: `provision/1` answers `mechanism_ref: "fake-" <> id`; no migrated test reads the ref.
  - Fault-injection: packages/lagrange_hosting/lib/lagrange/test_kit/mechanism.ex -- `last/1` answers `nil` for every callback
  - Caught-by: packages/lagrange_hosting/test/lagrange/test_kit/mechanism_test.exs -- a healthy double moves the status and records each call in order; and packages/lagrange_hosting/test/lagrange/hosting/sandbox_image_test.exs -- the record and the mechanism both receive the configured image

## 2. The given name and the fallback

- [x] 2.1 Hosting registers `given: [:sandbox]` (`sandbox: :failing`, `sandbox: :healing`) under its `lagrange_given` app env; `Generators.environment/1` with no registered stack installs the double under `:elixir` instead of raising. Verify: test keyed `testing/FR-311/S4`; oracle: the environment's `target_stack` and `Mechanism.installed?/0`.
  - Decided 2026-10-30: the fallback installs rather than raises, so a package test needs no stack configuration to build an environment (product rule: tolerate what the kit can repair).
  - Fault-injection: packages/lagrange_hosting/lib/lagrange/test_kit/generators.ex -- `derived_stack/0` raises on `:no_registered_stack` as before
  - Caught-by: packages/lagrange_hosting/test/lagrange/test_kit/given_names_test.exs -- a deployment named :live is live; and packages/lagrange_hosting/test/lagrange/test_kit/mechanism_test.exs -- an environment built with no stack registered takes the double's

## 3. Migrate Lagrange's callers

- [x] 3.1 The four hosting tests that each defined a `RecordingMechanism` (`limits_test`, `sandbox_image_test`, `service_port_test`, `workspace_path_test`) install the double under `:recording` and read `Mechanism.last(:provision)`; `given_names_test` drops its `:stub` stack and asserts the fallback's `:elixir`. Verify: the five files pass with `--include machine_global` (21/21) and `test/lagrange/test_kit/` (12/12).
  - Before/after: limits 182 → 146, sandbox_image 144 → 110, service_port 170 → 134, workspace_path 174 → 140, given_names 33 → 26 lines.
  - Decided 2026-10-30: the four stay `:machine_global`; the tag is for `Lagrange.Hosting.DataStore`'s `CREATE DATABASE`, not the mechanism.

## 4. Docs

- [x] 4.1 Hosting usage-rules names the double's functions; `docs/agents/testing-fixtures.md` says to stand a mechanism in with it; hosting CHANGELOG Unreleased. Verify: `mix precommit` (new_exports, package_surface) passes.

## 5. Prove it on axonn

- [x] 5.1 Rewrite three axonn C/D files in a scratch copy onto the double and record the line counts. Verify: the counts below.
  - Scratch copies: `scratchpad/c3/` of this lane (not runnable against axonn's pin; the product adopts the double in its own change, retiring `Axonn.TestSupport.FakeMechanism` and `HealingMechanism`).
  - `apps/axonn/test/axonn/hosting/sandbox_status_test.exs`: 69 → 59 lines (the `FakeMechanism` module and its setup become `Mechanism.install(:healthy, stack: :fake)`).
  - `apps/axonn/test/axonn/hosting/credentials_repair_test.exs`: 75 → 69 lines (the `RepairMechanism` module goes).
  - `apps/axonn/test/axonn/release/relaunch_failed_sandboxes_test.exs`: 75 → 64 lines (`given: [:sandbox]` replaces `HealingMechanism.setup/1`; `Generators.environment/1` replaces the tenant, project and environment chain; the default `:absent` status replaces `set_status`).
