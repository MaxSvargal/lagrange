## ADDED Requirements

### Requirement: `agents/FR-548` — a skipped dependency check that raced another build runs again with the check

When the form of a sandbox mix task that skips mix's dependency check
(`agents/FR-354`) exits non-zero and its output holds a build-race
signature, the platform SHALL remove the dependency fingerprint marker
and run the task once more with mix's full dependency check, and the
step SHALL answer that rerun's exit status and output. The signatures
are: a module that "is not loaded and could not be found", "Waiting for
lock on the build directory", or a compilation error raised by an
`UndefinedFunctionError`. A skipped form that fails without a signature
SHALL answer its own status and output and SHALL NOT run again.

#### Scenario: a raced step passes on the checked rerun {#agents/FR-548/S1}
- **GIVEN** an application whose fingerprint marker matches, and a skipped `mix ash.codegen add_users` that prints "Waiting for lock on the build directory" and "module Iter is not loaded and could not be found", or a compilation error raised by `UndefinedFunctionError`, and exits 1
- **WHEN** the step runs and the checked form exits 0
- **THEN** the step exits 0 with the checked form's output only, and the next step skips the check again

#### Scenario: a raced step that fails again answers the rerun {#agents/FR-548/S2}
- **GIVEN** the application of S1 whose checked `mix test` exits 2
- **WHEN** the step runs
- **THEN** it exits 2 with the checked form's output, and the next step runs with the check

#### Scenario: a genuine failure is not run again {#agents/FR-548/S3}
- **GIVEN** a skipped `mix test` that prints "1 test, 1 failure" and an `UndefinedFunctionError` outside a compilation error, and exits 1
- **WHEN** the step runs
- **THEN** it exits 1 with that output, and mix ran once

### Requirement: `sandbox/FR-319` — the probe asks a route by its percent-encoded path

When `Lagrange.Hosting.Probe` asks a route or a linked asset of a hosted
application, it SHALL send the path with every character a request
target may not hold percent-encoded, keeping an escape the path already
holds, and a failure SHALL name the path as the router declares it.

#### Scenario: a route in Cyrillic is asked encoded {#sandbox/FR-319/S1}
- **GIVEN** an application that answers 200 at `/%D0%9A%D0%BE%D0%BD%D1%82%D0%B0%D0%BA%D1%82%D1%8B`
- **WHEN** the probe asks `/Über-uns` and the already-encoded form of it
- **THEN** both answer, and a page at `/é` linking `/assets/%C3%B1.js` passes the links check

#### Scenario: a failure names the readable path {#sandbox/FR-319/S2}
- **GIVEN** an application that answers 500 at the encoded `/Über-uns`
- **WHEN** the probe asks `/Über-uns`
- **THEN** the failure reads "/Über-uns answered 500"

## MODIFIED Requirements

### Requirement: `sandbox/FR-312` — the mix commands of one sandbox that build into one build directory run one at a time

The mix commands sent to one sandbox that build into one build directory SHALL run one at a time, in the order they get that directory's turn, so two never race for one build directory. A mix command's build directory is the one its `MIX_ENV` names, and the default one when the command sets none or sets `dev`. A command that is not a mix command, a mix command that builds into another build directory, and a command for another sandbox SHALL NOT wait for that turn. A mix command run while the same caller holds the turn SHALL run at once.

#### Scenario: two mix commands for one sandbox take turns {#sandbox/FR-312/S1}

- **WHEN** two mix commands are sent to one sandbox at the same time
- **THEN** the second starts only after the first ended

#### Scenario: other sandboxes and other commands do not wait {#sandbox/FR-312/S2}

- **GIVEN** a mix command holds a sandbox's turn, and runs a nested mix command itself
- **WHEN** a command that is not mix is sent to that sandbox, and a mix command to another sandbox
- **THEN** the nested command and both others run without waiting for the turn

#### Scenario: a test build and a dev build run side by side {#sandbox/FR-312/S3}

- **GIVEN** a `MIX_ENV=test` mix command holds a sandbox's turn
- **WHEN** a mix command that sets no `MIX_ENV` is sent to that sandbox
- **THEN** both have started before either ends
