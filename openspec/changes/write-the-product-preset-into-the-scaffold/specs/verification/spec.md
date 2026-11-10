## MODIFIED Requirements

### Requirement: `verification/FR-066` — a generated app has precommit and prepush from the package

`LagrangeGen.dependencies/0` SHALL include
`{:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}`,
and the build's release SHALL vendor `gatehouse` beside the other framework
packages. A generated app SHALL get a `.gatehouse.exs` and the aliases
`precommit: "gatehouse.run precommit"` and
`prepush: "gatehouse.run prepush"`. Its `.gatehouse.exs` SHALL name the
product preset (`testing/FR-1132`) and list only the generator's own
checks after it: the test-hygiene check, the restated-dependencies check
(`platform/FR-105`) and the encapsulated-libraries check. The default
`.gatehouse.exs` that `mix lagrange_gen.install` and
`mix lagrange_kernel.install` write SHALL name the same preset.
In a generated app the test-hygiene step SHALL print its findings and
SHALL NOT fail the gate (`testing/FR-054`: a generated app gets advice,
never a refusal).

#### Scenario: the scaffold depends on the package {#verification/FR-066/S1}
- **WHEN** `LagrangeGen.dependencies/0` is called and the release's package list is read
- **THEN** the list holds the `gatehouse` entry with `only: [:dev, :test], runtime: false`
- **AND** the release vendors `gatehouse`

#### Scenario: a generated app's gates are the default set {#verification/FR-066/S2}
- **WHEN** `priv/base/.gatehouse.exs` in `packages/lagrange_gen` is evaluated and its gates are expanded as `mix gatehouse.brief --gates` expands them
- **THEN** precommit is the product preset's precommit steps followed by `test_hygiene`, `restated deps` and `encapsulated libraries`, and prepush is the preset's prepush steps followed by the same three
- **AND** `mix.exs.eex` holds the `precommit` and `prepush` aliases

#### Scenario: a hygiene finding in a generated app is advice {#verification/FR-066/S3}
- **WHEN** the generated app's `test_hygiene` step runs over a test that calls `Process.sleep/1`
- **THEN** the step prints the file, line and replacement, and its result is `:ok`

#### Scenario: the generator's installer writes the preset {#verification/FR-066/S4}
- **GIVEN** a product with no `.gatehouse.exs`
- **WHEN** `mix lagrange_gen.install` runs
- **THEN** the `.gatehouse.exs` it writes says `gates: [preset: :product]` and lists `usage_rules`, and a product that already had a `.gatehouse.exs` keeps it unchanged

#### Scenario: the kernel's installer writes the preset {#verification/FR-066/S5}
- **GIVEN** a product with no `.gatehouse.exs`
- **WHEN** `mix lagrange_kernel.install` runs
- **THEN** it writes a `.gatehouse.exs` that says `gates: [preset: :product]`, and a product that already had a `.gatehouse.exs` keeps it unchanged
