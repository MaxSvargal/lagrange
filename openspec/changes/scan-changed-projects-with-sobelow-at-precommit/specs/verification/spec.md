## MODIFIED Requirements

### Requirement: `verification/FR-066` — a generated app has precommit and prepush from the package

`LagrangeGen.dependencies/0` SHALL include
`{:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}`
and `{:sobelow, "~> 0.15", only: [:dev, :test], runtime: false}`, and the
build's release SHALL vendor `gatehouse` beside the other framework
packages. A generated app SHALL get a `.gatehouse.exs` whose
`sobelow: [projects:]` names the app's root, and the aliases
`precommit: "gatehouse.run precommit"` and
`prepush: "gatehouse.run prepush"`. Its precommit SHALL run, in order:
compile with warnings as errors, unused-dependency check, format check,
the test-hygiene check, the restated-dependencies check
(`platform/FR-105`), the encapsulated-libraries check, Sobelow on the
app when the diff changes it (`gates/FR-006`) and quarantine. Its
prepush SHALL run the same steps over the whole tree, then the affected
tests. In a generated app the test-hygiene step SHALL print its findings
and SHALL NOT fail the gate (`testing/FR-054`: a generated app gets
advice, never a refusal).

#### Scenario: the scaffold depends on the package {#verification/FR-066/S1}
- **WHEN** `LagrangeGen.dependencies/0` is called and the release's package list is read
- **THEN** the list holds the `gatehouse` entry with `only: [:dev, :test], runtime: false`
- **AND** the list holds the `sobelow` entry with `only: [:dev, :test], runtime: false`
- **AND** the release vendors `gatehouse`

#### Scenario: a generated app's gates are the default set {#verification/FR-066/S2}
- **WHEN** `priv/base/.gatehouse.exs` and `priv/base/mix.exs.eex` in `packages/lagrange_gen` are read
- **THEN** the config names the steps `compile`, `deps.unlock`, `format`, `test_hygiene`, `restated deps`, `encapsulated libraries`, `sobelow` and `quarantine`, in that order, for precommit, and adds `test.affected` for prepush
- **AND** its `sobelow: [projects:]` is `"."`
- **AND** `mix.exs.eex` holds the `precommit` and `prepush` aliases

#### Scenario: a hygiene finding in a generated app is advice {#verification/FR-066/S3}
- **WHEN** the generated app's `test_hygiene` step runs over a test that calls `Process.sleep/1`
- **THEN** the step prints the file, line and replacement, and its result is `:ok`
