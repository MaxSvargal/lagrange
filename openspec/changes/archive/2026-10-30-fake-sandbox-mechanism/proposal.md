## Why

Every test that provisions, starts or probes a sandbox writes its own
`ExSandbox.Mechanism` double: Lagrange's hosting suite has four copies of
`RecordingMechanism`, and axonn has `FakeMechanism`, `HealingMechanism`,
`RepairMechanism` and a test-local one in several sandbox tests. Each copy
is an Agent, a `with_config` of `:sandbox_mechanisms` and eight callbacks.
`Lagrange.Hosting.Test.Generators.environment/1` raises when no stack is
registered, so a test that only needs an environment row has to register a
double first.

## What Changes

- `Lagrange.Hosting.Test.Mechanism` ships in hosting's `lib/` (test env
  only): one `ExSandbox.Mechanism` double a test installs for itself.
  - `install/2` registers it under a stack for the calling test and the
    processes it starts, in mode `:healthy`, `:failing` or `:healing`.
  - `calls/0`, `calls/1` and `last/1` read what it was asked;
    `fail_next/2`, `heal/0`, `set_status/2` and `status_of/1` steer it.
- A `given: [:sandbox]` name installs it (`given: [sandbox: :failing]`
  picks a mode).
- `environment/1` with no registered stack installs the double and takes
  its stack instead of raising.
- Lagrange's four `RecordingMechanism` copies move onto it.

## Non-Goals

- Egress: `update_egress/2` and `address/2` stay unimplemented; no
  Lagrange or axonn test double implements them.
- Rewriting axonn's tests: this change proves the double on scratch copies
  only; the product adopts it in its own change.

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: a test installs a sandbox mechanism double scoped to itself
  (new `testing/FR-311`).

## Impact

- `packages/lagrange_hosting/lib/lagrange/test_kit/mechanism.ex`,
  `generators.ex`, `mix.exs`.
- Hosting tests: `limits_test.exs`, `sandbox_image_test.exs`,
  `service_port_test.exs`, `workspace_path_test.exs`,
  `test_kit/given_names_test.exs`.

## Consumers

- axonn: `apps/axonn/test/support/fake_mechanism.ex`,
  `healing_mechanism.ex` and the test-local doubles in
  `hosting/sandbox_status_test.exs`, `hosting/credentials_repair_test.exs`,
  `release/relaunch_failed_sandboxes_test.exs`.
- Lagrange's hosting suite (four `RecordingMechanism` copies).

Cost: one test-only module of about 200 lines.
Escape hatch: a test still registers its own module under
`:sandbox_mechanisms`; `install/2` does nothing a hand-written double cannot.
