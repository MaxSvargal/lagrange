## ADDED Requirements

### Requirement: `deployment/FR-2204` - a steward pass runs a prebuilt tree and takes no build lock

The converge SHALL compile the steward's checkout, when its HEAD or `mix.lock` moved, into a build directory named by that HEAD. The steward's, health and waste units SHALL run on the build directory of the checkout's HEAD without compiling or checking dependencies, and SHALL NOT take Mix's build lock. A unit whose build directory is missing SHALL not start, naming the directory.

#### Scenario: the units run the HEAD's build without compiling {#deployment/FR-2204/S1}
- **GIVEN** the rendered `loop_host` role for a host with the steward
- **WHEN** the steward, health and waste unit files are read
- **THEN** each sets the build path of the checkout's HEAD and starts its task without compiling or checking dependencies

#### Scenario: two passes at once do not wait on each other {#deployment/FR-2204/S2}
- **GIVEN** a checkout compiled into its HEAD's build directory and another process holding Mix's build lock of the checkout
- **WHEN** a steward pass starts as its unit starts it
- **THEN** the pass ends within its own run time and never waits on the lock

### Requirement: `deployment/FR-2205` - the steward's units run through `lagrange-as`

Every unit the `loop_host` role writes for the steward's account SHALL start its commands through `lagrange-as` with that account, so mise's state and cache are under the account's home.

#### Scenario: a steward unit's command goes through the helper {#deployment/FR-2205/S1}
- **GIVEN** the rendered `loop_host` role for a host with the steward
- **WHEN** the steward, health and waste unit files are read
- **THEN** every `ExecStart` and `ExecCondition` starts with the `lagrange-as` path and the steward's account
