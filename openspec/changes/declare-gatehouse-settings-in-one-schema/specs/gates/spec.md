## ADDED Requirements

### Requirement: `gates/FR-036` - each section of the gate settings is validated by the schema its module owns

Each section of `.gatehouse.exs` SHALL be validated against one schema
declared by the module that reads it, giving every key its type, default
and doc. A nested key the schema does not name, or a value of the wrong
type, SHALL fail the read with the key path, the offending value and the
known keys at that path. While an extension named under `extensions:` is
not loaded, the keys no loaded schema claims SHALL be listed as
`unvalidated: <key> (<extension> not loaded)` in the read's warnings and
in `mix gatehouse.config`, never accepted in silence. The file SHALL be
evaluated once per run, not once per lookup.

#### Scenario: a typo inside a section {#gates/FR-036/S1}
- **GIVEN** a `.gatehouse.exs` with `heavy: [docker_free_flor: 1]`
- **WHEN** any gate task reads the settings
- **THEN** it fails naming `heavy.docker_free_flor` and listing the keys `heavy` knows

#### Scenario: a wrong type {#gates/FR-036/S2}
- **GIVEN** `tests: [offload_wait: "ten"]`
- **WHEN** the settings are read
- **THEN** the read fails naming `tests.offload_wait`, `"ten"` and the expected type

#### Scenario: an unloaded extension is named, not trusted {#gates/FR-036/S3}
- **GIVEN** `extensions: [Missing.Ext]`, a module that is not loaded, and a top-level key `missing: [a: 1]`
- **WHEN** `mix gatehouse.config` runs
- **THEN** it exits 0, prints `unvalidated: missing (Missing.Ext not loaded)`, and every other section is still validated

#### Scenario: one evaluation per run {#gates/FR-036/S4}
- **GIVEN** a `.gatehouse.exs` that appends a line to a file each time it is evaluated
- **WHEN** one `mix gatehouse.run precommit` reads ten settings
- **THEN** the file holds one line

### Requirement: `gates/FR-037` - an environment variable changes a setting only through one declared table

The platform SHALL read an environment variable only through one table
whose rows give the name, the setting path it overrides or the signal it
carries, its type, its doc and `set_by:` (`:any` or `:person`). A read of
a `GATEHOUSE_*` or `LAGRANGE_*` name the table does not hold SHALL raise
naming the table. The package-surface step SHALL report a direct read of
the process environment under `packages/gatehouse/lib`, as for every
other package, outside the module that owns the table. A test seam SHALL
be a row with `set_by: :test`, which a run outside the test environment
ignores and names.

#### Scenario: a declared override {#gates/FR-037/S1}
- **GIVEN** the table row `GATEHOUSE_KEEP_GOING` overriding `gates.keep_going`, and the variable set to `1`
- **WHEN** `mix gatehouse.config gates.keep_going` runs
- **THEN** it prints `true` with the source `env GATEHOUSE_KEEP_GOING`

#### Scenario: an undeclared name {#gates/FR-037/S2}
- **GIVEN** no row for `GATEHOUSE_NEW_KNOB`
- **WHEN** platform code reads `GATEHOUSE_NEW_KNOB` through the settings
- **THEN** the read raises naming `GATEHOUSE_NEW_KNOB` and the table's module

#### Scenario: no exemption for the gate package {#gates/FR-037/S3}
- **GIVEN** a fixture module under `packages/gatehouse/lib` that calls `System.get_env("GATEHOUSE_X")`
- **WHEN** `mix gatehouse.step package_surface` runs
- **THEN** it reports the file and line as an environment read outside the settings module

#### Scenario: a test seam outside tests {#gates/FR-037/S4}
- **GIVEN** a row with `set_by: :test` and its variable set in a `MIX_ENV=dev` run
- **WHEN** a gate run reads it
- **THEN** the value is ignored and the run header names the ignored variable

### Requirement: `gates/FR-038` - `mix gatehouse.config` shows any setting and where it came from

`mix gatehouse.config` SHALL print every resolved setting whose value is
not its default, one per line, with its source: `default`,
`.gatehouse.exs`, `seat <path>` or `env <NAME>`. `mix gatehouse.config KEY`
SHALL print one setting by its key path and its source, and exit 1
naming the nearest known keys when the path is unknown. `--explain` SHALL
add the type, the default, the doc, the owning module, each variable that
can override it and that variable's `set_by:`. `--json` SHALL print the
same data as one JSON object.

#### Scenario: the source of a value {#gates/FR-038/S1}
- **GIVEN** `base: "develop"` in `.gatehouse.exs`
- **WHEN** `mix gatehouse.config base` runs
- **THEN** it prints `develop` and `.gatehouse.exs`

#### Scenario: explain names the variable and who may set it {#gates/FR-038/S2}
- **GIVEN** the row `GATEHOUSE_BASE` overriding `base` with `set_by: :person`
- **WHEN** `mix gatehouse.config base --explain` runs
- **THEN** it prints the type, the default `main`, the doc, `Gatehouse.Config`, and `GATEHOUSE_BASE (set_by: person)`

#### Scenario: an unknown key path {#gates/FR-038/S3}
- **WHEN** `mix gatehouse.config heavy.slott` runs
- **THEN** it exits 1 and names `heavy.slot`

### Requirement: `gates/FR-039` - the resolved settings are written where hooks read them

`mix gatehouse.config --write` SHALL write the resolved settings as JSON to
`gatehouse/config.json` under the checkout's common git directory, with
`sources`, the SHA-256 of `.gatehouse.exs` and of the seat file it read,
and `written_at`. `mix gatehouse.githooks` and `mix setup` SHALL run it.
`mix gatehouse.config --fresh` SHALL exit 0 when the file's `sources`
match the files on disk, and exit 1 naming the changed file otherwise. A
computed value, such as a base read from a product's own variable, SHALL
be written as its resolved value.

#### Scenario: a computed base is resolved {#gates/FR-039/S1}
- **GIVEN** `base: System.get_env("PRODUCT_BASE", "main")` and `PRODUCT_BASE=develop`
- **WHEN** `mix gatehouse.config --write` runs
- **THEN** `config.json` under the common git directory holds `"base": "develop"`

#### Scenario: one file for every worktree {#gates/FR-039/S2}
- **GIVEN** a checkout with a linked worktree
- **WHEN** `--write` runs in the main checkout
- **THEN** the linked worktree's `git rev-parse --git-common-dir` resolves to the directory holding the same `gatehouse/config.json`

#### Scenario: a stale file is named {#gates/FR-039/S3}
- **GIVEN** a written `config.json` and then an edit to `.gatehouse.exs`
- **WHEN** `mix gatehouse.config --fresh` runs
- **THEN** it exits 1 naming `.gatehouse.exs`

### Requirement: `gates/FR-040` - a run records the settings it ran under

A gate run's header SHALL print each non-default setting as `key=value
(source)`, or `settings: default`. Each verdict row and catch-ledger row
SHALL carry `settings`, the fingerprint of the non-default settings that
can change a verdict, so two rows with different settings never read as
the same run. A setting's schema entry SHALL say whether it changes a
verdict; a setting that only changes output or timing SHALL not enter the
fingerprint.

#### Scenario: the header names a non-default setting {#gates/FR-040/S1}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1`
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** its header holds `gates.keep_going=true (env GATEHOUSE_KEEP_GOING)`

#### Scenario: the fingerprint follows the verdict-changing settings {#gates/FR-040/S2}
- **GIVEN** two runs on one tree, the second with a verdict-changing setting changed and an output-only setting changed
- **WHEN** both record a verdict
- **THEN** the rows' `settings` differ; with only the output-only setting changed they are equal

### Requirement: `gates/FR-041` - one section per concept, and non-gate settings in their extension's section

Heavy-run settings SHALL be one section, `heavy`. Session accounting
settings (`sessions`, `prices`, `prices_as_of`) SHALL live in the
validated section of the extension whose package reads them, and loop
settings in `loop`. A top-level `heavy_run`, `sessions`, `prices` or
`prices_as_of` key SHALL fail the read naming the key's new path.

#### Scenario: the old heavy section {#gates/FR-041/S1}
- **GIVEN** `heavy_run: [docker_free_floor: 3_000_000_000]`
- **WHEN** the settings are read
- **THEN** the read fails naming `heavy.docker_free_floor`

#### Scenario: prices at the top level {#gates/FR-041/S2}
- **GIVEN** `prices: %{}` at the top level
- **WHEN** the settings are read
- **THEN** the read fails naming the extension section that now holds `prices`

#### Scenario: the moved keys are read from their new home {#gates/FR-041/S3}
- **GIVEN** the session accounting keys under the extension's section
- **WHEN** `mix gatehouse.sessions` runs
- **THEN** it prices the transcript with that table and its date

### Requirement: `gates/FR-042` - per-machine facts live in a seat file, not the repository

The settings SHALL read `~/.config/lagrange/seat.exs`, the seat file,
for `host`, `seat`, `handback` (`host`, `path`, `remote`) and
`consumer_roots`, after defaults and `.gatehouse.exs` and before declared
environment overrides. A `.gatehouse.exs` value for one of these keys
SHALL fail the read naming the seat file and `mix gatehouse.seat.install`.
`mix gatehouse.seat.install` SHALL write the keys it is given into the
seat file, keep the ones it is not, and print the resulting file. The
default git remote and the seat port SHALL each be one setting with one
default.

#### Scenario: the hand-back host comes from the seat {#gates/FR-042/S1}
- **GIVEN** a seat file with `handback: [host: "builder@seat", path: "/srv/prepush/repo"]` and no `handback:` in `.gatehouse.exs`
- **WHEN** `mix gatehouse.config handback.host` runs
- **THEN** it prints `builder@seat` with the source `seat ~/.config/lagrange/seat.exs`

#### Scenario: a machine fact in the repository {#gates/FR-042/S2}
- **GIVEN** `heavy: [seat: "mac"]` in `.gatehouse.exs`
- **WHEN** the settings are read
- **THEN** the read fails naming the seat file and `mix gatehouse.seat.install --seat mac`

#### Scenario: install keeps what it is not given {#gates/FR-042/S3}
- **GIVEN** a seat file with `seat: "mac"`
- **WHEN** `mix gatehouse.seat.install --consumer-root ../product` runs
- **THEN** the file holds `seat: "mac"` and `consumer_roots: ["../product"]`

#### Scenario: no seat file {#gates/FR-042/S4}
- **GIVEN** no seat file
- **WHEN** a gate reads `handback.host`
- **THEN** it reads nil, and the hand-back runs its heavy tiers on the workstation as with no host configured
