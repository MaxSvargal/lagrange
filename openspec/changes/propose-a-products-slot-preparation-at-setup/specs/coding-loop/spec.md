## ADDED Requirements

### Requirement: `coding-loop/FR-654` - setup proposes a product's slot preparation from its signs

`mix lagrange.loop setup` SHALL print the `loop: [prepare:]` a product's
signs call for when its `.gatehouse.exs` sets no `prepare:`. A project
with an `assets/` directory and an `assets.build` alias in its `mix.exs`
calls for `["assets.build"]` when it is the root, and for `["cmd",
"--app", APP, "mix", "assets.build"]` when it is the umbrella app `APP`
under `apps/`. Setup SHALL print nothing about `prepare:` when there are
no signs or when `.gatehouse.exs` sets `prepare:`, and SHALL NOT write
`.gatehouse.exs`.

#### Scenario: a root project with assets {#coding-loop/FR-654/S1}
- **GIVEN** a project with `assets/`, an `assets.build` alias in its `mix.exs` and no `prepare:` in `.gatehouse.exs`
- **WHEN** `mix lagrange.loop setup` reads its signs
- **THEN** it prints `prepare: [["assets.build"]]` and `.gatehouse.exs` is unchanged

#### Scenario: an umbrella app with assets {#coding-loop/FR-654/S2}
- **GIVEN** an umbrella whose `apps/web` has `assets/` and an `assets.build` alias, and whose `apps/core` has neither
- **WHEN** setup reads its signs
- **THEN** it proposes `[["cmd", "--app", "web", "mix", "assets.build"]]` only

#### Scenario: no signs, or a written prepare {#coding-loop/FR-654/S3}
- **GIVEN** a project with `assets/` and no `assets.build` alias, and a second project with both signs and `loop: [prepare: []]`
- **WHEN** setup reads the signs of each
- **THEN** it proposes nothing for either
