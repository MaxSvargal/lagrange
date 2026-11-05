## ADDED Requirements

Reason (`testing/FR-931`): the `lagrange` schema and its contract template
promise a contract verifier and its exit codes, and no Lagrange code
provides one. Only one product holds the task.

### Requirement: `verification/FR-1077` - a product configures the contract verifier and keeps no copy

`gatehouse_openspec` SHALL ship `mix gatehouse.openspec.ash_verify`. A product SHALL
configure it only under `openspec: [ash_verify: [...]]` in `.gatehouse.exs`,
with the keys `domains`, `app`, `capabilities`, `solo_task` and `parallel`,
and the task SHALL refuse any other key. With no key set, it SHALL grade the
Ash domains of the `ash_codegen: [projects:]` apps and SHALL run a scenario
that names no app in the project root. Its code SHALL name no product.

#### Scenario: a product's settings are used {#verification/FR-1077/S1}
- **GIVEN** `.gatehouse.exs` sets `trees: ["packages", "apps"]` and `ash_verify: [domains: {Shop.Config, :domains, []}, app: "shop", capabilities: %{"printer" => true}]`
- **WHEN** the task grades a change whose scenario names no app
- **THEN** it reads the domains that function returns, runs the scenario in `apps/shop` with the root's `deps`, and treats `printer` as a capability alongside the package's own probes

#### Scenario: nothing set {#verification/FR-1077/S2}
- **GIVEN** `.gatehouse.exs` has no `ash_verify:` key and `ash_codegen: [projects: [{".", :shop}]]`
- **WHEN** the task grades a change
- **THEN** it reads the `ash_domains` of `:shop`, runs each scenario that names no app in the root, and probes only the package's capabilities

### Requirement: `verification/FR-1078` - the verifier's exit code ranks what it found

The task SHALL exit 0 when every claim of `contract.yaml` holds and every
scenario passes, 1 for remaining work, 2 for scope creep against the
change's `.baseline.json`, and 3 when it cannot grade. When more than one
applies, 3 SHALL outrank 2, which SHALL outrank 1. It SHALL name each
unmet claim by the criterion id it derives from the contract's structure.
A contract key outside the graded vocabulary that carries content, a
module the DSL lacks that the contract does not mark `added` or `removed`,
and a contract that states nothing SHALL each be exit 3. Under `--strict`,
a change with no `.baseline.json` SHALL be exit 2.

#### Scenario: remaining work is named {#verification/FR-1078/S1}
- **WHEN** a contract declares an attribute the DSL does not hold
- **THEN** the task exits 1 and names `resource:<module>/attribute:<name>`

#### Scenario: creep outranks remaining work {#verification/FR-1078/S2}
- **WHEN** an attribute the contract declares is missing and another, which neither the contract nor the baseline holds, is present
- **THEN** the task exits 2

#### Scenario: an ungraded key outranks creep {#verification/FR-1078/S3}
- **WHEN** a contract with scope creep and a failing scenario also carries `invariants:` with content
- **THEN** the task exits 3, and without `invariants:` it exits 2

#### Scenario: strict with no baseline {#verification/FR-1078/S4}
- **WHEN** the task runs with `--strict` on a change with no `.baseline.json` and nothing else to report
- **THEN** it exits 2

### Requirement: `verification/FR-1079` - a capability is graded only where a probe answers for it

The task SHALL answer each name in a contract's `requires:` by a probe:
the package's own (`docker`, `sandbox_exec`, `gitlab-runner`, `linux`,
`systemd`, `production-host`), or one the product sets, each a boolean,
an MFA or a function of no arguments. A probe answering `nil`, `false` or
`""` SHALL make the task exit 3 and list the name as missing. A name no
probe answers for SHALL make the task exit 3 and list it under
`unknown_capabilities`. The package's probes SHALL read no environment
variable.

#### Scenario: an unknown name {#verification/FR-1079/S1}
- **WHEN** a contract requires `quantum-annealer` and no probe answers for it
- **THEN** the task exits 3 and lists `quantum-annealer` under `unknown_capabilities`

#### Scenario: a product's probe {#verification/FR-1079/S2}
- **WHEN** a contract requires `browser`, the product's probe for it answers `"1"`, and an attribute the contract declares is missing
- **THEN** the task exits 1, lists no capability as missing or unknown, and names the attribute

### Requirement: `verification/FR-1080` - a scenario is graded by the tagged tests inside its change

The task SHALL grade each scenario of `contract.yaml` by running the
tests under the change directory that carry its id as a `scenario:` tag,
reported through `LagrangeTestKit.ScenarioReport`. A test path outside the
change SHALL be ungradeable and SHALL NOT run. A scenario no test carries
the tag of SHALL be ungradeable, not passed. A scenario that fails in a
run with others SHALL be re-run alone, through the product's `solo_task`
when it names one; if it then passes, it SHALL count as passed and be
listed `order_dependent`.

#### Scenario: a test outside the change {#verification/FR-1080/S1}
- **WHEN** a scenario names `../shop/test/item_test.exs`
- **THEN** it is ungradeable, naming the path, and no test runs

#### Scenario: no test carries the tag {#verification/FR-1080/S2}
- **WHEN** the scenario's file runs and every test in it is excluded
- **THEN** the scenario is ungradeable with "no test carries the tag for this scenario"

#### Scenario: a failure only beside the others {#verification/FR-1080/S3}
- **WHEN** two scenarios fail when run together and each passes alone, with and without a `solo_task`
- **THEN** both count as passed and both are listed `order_dependent`, and under `--isolate none` both stay failed
