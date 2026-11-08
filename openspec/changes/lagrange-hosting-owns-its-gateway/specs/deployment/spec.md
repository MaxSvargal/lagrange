## ADDED Requirements

### Requirement: `deployment/FR-274` — a deploy step may run after the build

A roles manifest MAY name `after_build` deploy steps (`deployment/FR-273`). A deploy SHALL run each one as the build account in the build checkout, after the product release is built and before any `before_cutover` step, told the product and the built release's directory. A step that exits non-zero SHALL stop the deploy before the cutover with the serving release untouched.

#### Scenario: an after-build step sees the built release {#deployment/FR-274/S1}
- **GIVEN** a registered extension whose manifest names an `after_build` step
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the step runs as the build account after the build, with the built release's directory, and before the extension's `before_cutover` steps

#### Scenario: a failing after-build step {#deployment/FR-274/S2}
- **GIVEN** a declared `after_build` step that exits 1
- **WHEN** the deploy runs
- **THEN** it stops naming the step, and the activate does not run

### Requirement: `deployment/FR-275` — a package declares the host commands it adds

A roles manifest MAY name host commands, each a name and a script in the package. `mix host.run NAME` SHALL run the declared script on the product's host as root with the product named, and SHALL report the names the registered manifests declare when `NAME` is none of them. A command name two manifests declare SHALL be refused when the manifests are read.

#### Scenario: a declared command runs on the host {#deployment/FR-275/S1}
- **GIVEN** a registered extension whose manifest declares the command `gateway`
- **WHEN** the operator runs `mix host.run gateway --dry-run`
- **THEN** the ssh line runs that package's script as root with `LAGRANGE_PRODUCT` set

#### Scenario: an unknown command {#deployment/FR-275/S2}
- **GIVEN** registered manifests that declare only `gateway`
- **WHEN** the operator runs `mix host.run nope`
- **THEN** it exits non-zero, names `gateway`, and connects to no host

### Requirement: `deployment/FR-276` — the host toolkit names no package

The host toolkit's library and scripts SHALL name no other package's unit, release, binary or path; what a package runs on the host comes from its manifest. The units a deploy's log window reads SHALL be the product's own and the units the registered manifests declare.

#### Scenario: a package unit in the log window {#deployment/FR-276/S1}
- **GIVEN** a registered manifest that declares the unit `ex-sandbox-gateway.service`, and a product whose manifests declare none
- **WHEN** the log window's units are read for each
- **THEN** the first holds the product's units and `ex-sandbox-gateway.service`, the second only the product's

#### Scenario: a package name creeps into the toolkit {#deployment/FR-276/S2}
- **GIVEN** a line naming `ex_sandbox` added to the host toolkit's scripts
- **WHEN** the package's suite runs
- **THEN** a test fails naming the file and line
