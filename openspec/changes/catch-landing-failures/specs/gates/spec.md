## ADDED Requirements

### Requirement: `testing/FR-1412` - the preflight builds the static assets a checkout lacks

Before a gate's first step, the preflight SHALL find each project app
whose `mix.exs` defines an `assets.build` alias and whose
`priv/static/assets` is missing or older than the newest file under its
`assets/` directory, and SHALL run `mix assets.build` in that app,
printing one `environment:` line naming the app and that it built. When
an app's `assets/node_modules` is missing, the preflight SHALL run
`npm ci --prefix <dir>` first. When a build or install fails, the
preflight SHALL report the gap with its repair command, as for any
other missing input, and the gate SHALL NOT start.

#### Scenario: a fresh worktree gets its assets built {#testing/FR-1412/S1}
- **GIVEN** a checkout with an app whose `mix.exs` has an `assets.build` alias and no `priv/static/assets`
- **WHEN** the preflight runs
- **THEN** it runs `mix assets.build` in that app, prints a line naming the app, and returns ok

#### Scenario: built assets that are current are left alone {#testing/FR-1412/S2}
- **GIVEN** the app of S1 with `priv/static/assets` newer than every file under `assets/`
- **WHEN** the preflight runs
- **THEN** it builds nothing and prints no line for the app

#### Scenario: a failing build stops the gate {#testing/FR-1412/S3}
- **GIVEN** the app of S1 whose `assets.build` exits 1
- **WHEN** the preflight runs
- **THEN** it returns a gap naming the app and `mix assets.build`, and no step runs
