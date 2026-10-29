## Context

`Lagrange.Hosting.Registry` resolves a stack through
`Lagrange.Config.get_env(:lagrange_hosting, :sandbox_mechanisms)`, which
honours `LagrangeTestKit.Config.with_config/2`'s per-owner scope. Every
double in Lagrange and axonn uses that, plus an Agent for its state; they
differ only in what they record and how they fail.

## Goals / Non-Goals

**Goals:** one double that covers the four Lagrange copies and the axonn
doubles in the research list; safe under `async: true`; no stack config
needed to build an environment.

**Non-Goals:** see proposal.md.

## Decisions

- **The Agent's pid lives in the test's config scope**, under
  `{:lagrange_hosting, Lagrange.Hosting.Test.Mechanism}`, not under a
  registered name, so two async tests never share state. The callbacks
  find it the way the registry finds the module.
- **Three modes and `fail_next/2`.** `:healing` is axonn's
  `HealingMechanism` (first call per sandbox fails); `:failing` is its
  `RepairMechanism`'s failure arm; `fail_next/2` covers one failing call
  without a mode. Nothing asked for more.
- **`calls/0` keeps the sandbox struct**, so `last(:provision)` replaces
  `RecordingMechanism.last_sandbox/0` and an assertion on `template_ref` or
  `service_port` reads what the mechanism was handed.
- **`environment/1` installs the double on `:no_registered_stack`.** A test
  that registered a stack keeps it; an ambiguous registry still raises.
  Test code only: `Registry` itself keeps refusing to default.
- **`given: [:sandbox]`** has no dependencies, so a later `:environment`
  takes its stack.

## Reuse record

- `LagrangeTestKit.Config.with_config/2`: the owner scope, reused.
- `ExUnit.Callbacks.start_supervised!/1`: the Agent's lifetime.
- `Mimic`: rejected; the registry resolves a module from config, so a stub
  needs a module anyway, and Mimic's global mode breaks `async: true`.
- axonn's `FakeMechanism`, `HealingMechanism`, `RepairMechanism` and
  Lagrange's `RecordingMechanism` copies: merged into this one.

## Enforcement

- Tests keyed `testing/FR-311/S1`–`S4` in
  `packages/lagrange_hosting/test/lagrange/test_kit/mechanism_test.exs`.
- The compiler: `@behaviour ExSandbox.Mechanism` with `@impl true` on each
  callback.

## Risks / Trade-offs

- **A process outside the test's caller tree** (one the application
  started) does not see the double in an `async: true` test, as with any
  `with_config/2` value.
