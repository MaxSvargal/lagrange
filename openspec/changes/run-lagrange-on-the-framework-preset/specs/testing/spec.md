## ADDED Requirements

### Requirement: `testing/FR-1366` - the framework preset is the product preset plus packs

`Gatehouse.Preset` SHALL offer `:framework`, whose steps for each rung
are the `:product` steps, less the ones it declares inapplicable with a
reason, plus the checks of `Gatehouse.Pack.Framework` and of each module
in `gates: [packs:]`. A pack SHALL be a module whose `checks/0` returns
kernel checks (`verification/FR-1315`), and `packs:` SHALL apply under
every preset. A pack check that declares `replaces:` with a product step
and a reason SHALL run in that step's place, and the gate table SHALL
print every left-out or replaced step with its reason. A pack check
whose id equals a step the preset already runs SHALL stop the run
before its first step, naming the pack and the id. An unknown preset
SHALL stop the run naming the presets there are.

#### Scenario: product steps plus a pack {#testing/FR-1366/S1}
- **GIVEN** `gates: [preset: :framework, packs: [Fixture.Pack]]` and a pack check `api`
- **WHEN** `mix gatehouse.brief --gates` runs
- **THEN** the `precommit` table lists every `:product` precommit step the preset does not leave out, the checks of `Gatehouse.Pack.Framework`, and `api`

#### Scenario: a replaced step {#testing/FR-1366/S2}
- **GIVEN** the pack check `api` declaring `replaces: :graph` with a reason
- **WHEN** `mix precommit` runs
- **THEN** `graph` does not run, `api` runs, and the table row for `graph` names `api` and the reason

#### Scenario: a pack check that redefines a step {#testing/FR-1366/S3}
- **GIVEN** a pack check with the id `format` under `preset: :product`
- **WHEN** `mix precommit` runs
- **THEN** it exits 1 before any step, naming the pack and `format`

#### Scenario: an unknown preset {#testing/FR-1366/S4}
- **GIVEN** `gates: [preset: :frame]`
- **WHEN** `mix precommit` runs
- **THEN** it exits 1 naming `:product` and `:framework`

### Requirement: `testing/FR-1367` - every preset runs the extension's one OpenSpec check list

Every preset's `openspec_check` steps SHALL be the extension's
`checks/0`, in its order, followed by the `openspec_check` checks of the
repository's packs. The extension's `checks/0` SHALL list every OpenSpec
check module the extension ships, each at its declared level. `mix
gatehouse.openspec.check` and `mix gatehouse.run openspec_check` SHALL
run the same list.

#### Scenario: the same list under both presets {#testing/FR-1367/S1}
- **GIVEN** one fixture under `preset: :product` and one under `preset: :framework`
- **WHEN** `mix gatehouse.run openspec_check` runs in each
- **THEN** both run the same checks in the same order, `Freeze` and `ForwardReview` among them

#### Scenario: a pack's OpenSpec check comes last {#testing/FR-1367/S2}
- **GIVEN** a pack with one `openspec_check` check `local_rule`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** `local_rule` runs after the last check of `checks/0`, and `mix gatehouse.run openspec_check` lists the same order

#### Scenario: a shipped check left out of the list {#testing/FR-1367/S3}
- **GIVEN** a module under the extension's `lib/gatehouse/open_spec/` that implements `Gatehouse.Check` and is not in `checks/0`
- **WHEN** the extension's list test runs
- **THEN** it fails naming the module

### Requirement: `testing/FR-1368` - every product writer writes the product preset

`mix gatehouse.install`, `lagrange_gen`'s base `.gatehouse.exs`, `mix
lagrange_gen.install` and `mix lagrange_kernel.install` SHALL write
`gates: [preset: :product]` and SHALL write no step list. A writer whose
package ships its own checks SHALL add them as a pack in `gates:
[packs:]`. The generator's install SHALL render the same text as its
base template, from one source. A product any of these has just written
SHALL pass its first `mix precommit` with no edit and no `skip:` entry.

#### Scenario: the gatehouse install {#testing/FR-1368/S1}
- **GIVEN** a fresh Mix project
- **WHEN** `mix gatehouse.install` runs
- **THEN** `.gatehouse.exs` holds `gates: [preset: :product]` and no `precommit:` or `prepush:` step list

#### Scenario: the generator adds its pack {#testing/FR-1368/S2}
- **GIVEN** a product written by `mix lagrange_gen.install`
- **WHEN** its `.gatehouse.exs` is read
- **THEN** it holds `preset: :product` and `packs: [LagrangeGen.Checks]`, and its text equals the base template's

#### Scenario: the kernel install {#testing/FR-1368/S3}
- **GIVEN** a product written by `mix lagrange_kernel.install`
- **WHEN** its `.gatehouse.exs` is read
- **THEN** it holds `gates: [preset: :product]` and no step list

#### Scenario: a fresh product passes its first precommit {#testing/FR-1368/S4}
- **GIVEN** a product just written by `mix lagrange_gen.install`
- **WHEN** `mix precommit` runs in it with no edit
- **THEN** it exits 0, and its `.gatehouse.exs` holds no `skip:` entry

### Requirement: `testing/FR-1369` - skips and levels work the same for every gate

The `skip:` and `level:` entries of `verification/FR-1317` SHALL apply
alike under every preset, to a keyword step list and to a module gate. A
step's level SHALL come from its declaration and those entries only, and
SHALL NOT be decided inside its run function. A gate run with a variable
the settings schema marks as a retired skip switch set SHALL stop before
its first step, naming the variable and the `skip:` entry to write
instead.

#### Scenario: a module gate's skip {#testing/FR-1369/S1}
- **GIVEN** a module gate and `skip: [canary: [reason: "r", owner: "o", until: <next month>]]`
- **WHEN** `mix prepush` runs
- **THEN** `canary` does not run, and the table row names its reason, owner and end

#### Scenario: a lowered level on a module gate {#testing/FR-1369/S2}
- **GIVEN** a module gate, a step `prompt_names` with a finding, and `level: [prompt_names: [level: :report, owner: "o", until: <next month>]]`
- **WHEN** `mix precommit` runs
- **THEN** the finding is printed, the gate exits 0, and with the entry removed the same run exits 1

#### Scenario: a retired skip switch {#testing/FR-1369/S3}
- **GIVEN** a variable marked as a retired skip switch, set to `0`
- **WHEN** `mix prepush` runs
- **THEN** it exits 1 before any step, naming the variable and the `skip:` entry for the step it used to skip
