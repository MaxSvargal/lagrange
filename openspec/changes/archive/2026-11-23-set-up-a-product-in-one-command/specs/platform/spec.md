## ADDED Requirements

### Requirement: `platform/FR-335` - a product declares its toolchain in mise.toml

`mix lagrange_gen.install` and `mix lagrange_gen.new` SHALL write the product's `mise.toml` with the `[tools]` pins of the resolved Lagrange's `mise.toml`, `jq` among them, and a `setup` task that runs `mise install` then `mix setup`. `mix lagrange.upgrade` SHALL move those pins to the new ref's and SHALL keep every tool the product added itself.

#### Scenario: a fresh clone gets every tool from one command {#platform/FR-335/S1}
- **GIVEN** a product installed with `mix lagrange_gen.install`, cloned on a machine with mise and no Erlang, Elixir, node, `jq` or `openspec`
- **WHEN** the person runs `mise run setup`
- **THEN** each of those tools is installed at the resolved Lagrange's pin before `mix setup` starts

#### Scenario: an upgrade keeps the product's own tools {#platform/FR-335/S2}
- **GIVEN** a product `mise.toml` that pins one tool Lagrange does not pin
- **WHEN** `mix lagrange.upgrade REF` moves the pin to a ref whose `mise.toml` pins a newer Elixir
- **THEN** the product's `mise.toml` pins the newer Elixir and still pins its own tool

### Requirement: `platform/FR-336` - mix setup prepares a fresh clone and reports every gap

A product's `mix setup` SHALL run, in order: `deps.get`, the product's compose services, `ecto.setup` for each repo it configures, `lagrange.loop setup` when it depends on `lagrange_loop`, the schema link and the git hooks, the harness step, and the gate's preflight. Each step SHALL check before it acts. A failed step SHALL be named with its fix while the next step still runs, and the run SHALL then exit non-zero. A second run on a prepared checkout SHALL change nothing.

#### Scenario: a second run changes nothing {#platform/FR-336/S1}
- **GIVEN** a checkout on which `mix setup` has passed
- **WHEN** the person runs `mix setup` again
- **THEN** every step reports `ok`, no file or database changes, and it exits 0

#### Scenario: a missing Docker is one named gap {#platform/FR-336/S2}
- **GIVEN** a fresh clone on a machine without Docker
- **WHEN** the person runs `mix setup`
- **THEN** the compose and loop steps fail naming the Docker install and `LAGRANGE_LOOP_DATABASE_URL`, the schema, hooks and harness steps still run, and the run exits non-zero
