## MODIFIED Requirements

### Requirement: `testing/FR-922` — a product's suite runs under the platform's safety nets

The test kit's call SHALL install a network guard and a run watchdog unless the suite
replaces or turns off each one. An extension SHALL contribute the hooks its own concepts
need, and those hooks SHALL run only in a product that registers that extension. A hook
SHALL NOT name a product. The watchdog SHALL report what is running, and SHALL NOT name
a test that has finished as running.

#### Scenario: a test reaches an outside host {#testing/FR-922/S1}
- **WHEN** a test in a suite that passed no guard option makes a request to an outside host, untagged and unstubbed
- **THEN** the request raises and names the host

#### Scenario: a suite goes silent {#testing/FR-922/S2}
- **WHEN** a `setup_all` hangs past the silence limit in a suite that passed no watchdog option
- **THEN** the run stops and names what is running

#### Scenario: hooks follow the extension {#testing/FR-922/S3}
- **WHEN** a suite starts for a product that registers Hosting, and another for a product that does not
- **THEN** only the first runs the sandbox reaper and database sweeper

#### Scenario: a finished test is not named {#testing/FR-922/S4}
- **GIVEN** an async module whose test hangs, and another async module whose test has finished
- **WHEN** the run stops
- **THEN** it names the hanging test and not the finished one

## ADDED Requirements

### Requirement: `testing/FR-937` — a machine-wide share refuses a whole claim

A module SHALL NOT claim a machine-wide resource with `:exclusive`, because taking every unit at once starves against the other runs on the machine. The refusal SHALL name the share. It SHALL come before the claim waits, and when the kit's hook sees the declaration, as the module loads. A claim of units on the same share SHALL still be granted.

#### Scenario: a declaration fails its file as it loads {#testing/FR-937/S1}
- **WHEN** a module using the shares kit or the kit's data or conn case declares `shares: [name: :exclusive]` on a machine-wide resource
- **THEN** compiling it raises, naming the share

#### Scenario: a claim is refused without waiting {#testing/FR-937/S2}
- **GIVEN** a machine-wide resource with a unit held
- **WHEN** another process claims it with `:exclusive`
- **THEN** the claim raises at once, naming the share, and takes no unit

#### Scenario: other claims stand {#testing/FR-937/S3}
- **WHEN** a module declares a unit of a machine-wide resource, or `:exclusive` on a resource of its own run
- **THEN** the module compiles and its claim is granted
