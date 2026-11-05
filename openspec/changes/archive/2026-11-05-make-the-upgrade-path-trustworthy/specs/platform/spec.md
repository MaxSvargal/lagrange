## ADDED Requirements

### Requirement: `platform/FR-130` — a pin bump runs the new ref's task

Once `mix lagrange.upgrade <ref>` has moved the pin and fetched the new ref,
every later step of the bump SHALL run from the task code the new ref ships,
with the old ref as the start of the upgraders' range. When a later step
fails, the task SHALL put `mix.exs`, `mix.lock` and `deps/lagrange` back at
the old ref and exit non-zero. `--json` SHALL print the steps of both runs
as one list.

#### Scenario: a step the new ref adds runs on the first bump {#platform/FR-130/S1}
- **GIVEN** a framework whose new ref's `lagrange.upgrade` adds a step the pinned ref's task lacks
- **WHEN** the product runs `mix lagrange.upgrade <new>` once
- **THEN** that step's result is in the output, and the upgraders ran over the old ref to the new one

#### Scenario: a failure after the hand-off restores the old pin {#platform/FR-130/S2}
- **WHEN** an upgrader fails in the new ref's run
- **THEN** the task exits non-zero, and `mix.exs`, `mix.lock` and `deps/lagrange` hold the old ref

#### Scenario: the bump's JSON holds both runs {#platform/FR-130/S3}
- **WHEN** the task runs with `--json`
- **THEN** stdout is one JSON document whose `steps` start with `pin` and end with `message`

### Requirement: `platform/FR-131` — the gate and the bump read one package set

The `restated deps` gate step and the pre-pin check of `mix lagrange.upgrade`
SHALL take the Lagrange packages from one rule, read at one ref: each
dependency the product's `mix.exs` and `apps/*/mix.exs` declare that is a
package of the framework at that ref, and each package of the framework
those declare, transitively. A package's name outside a dependency
declaration SHALL NOT count. For the same product tree and the same ref,
both SHALL report the same findings. The upgrade's upgrader list and commit
message SHALL take the same set.

#### Scenario: a name in a comment does not add a package {#platform/FR-131/S1}
- **GIVEN** a product that declares `phoenix_live_dashboard`, which only `lagrange_admin_kit` declares, and whose `mix.exs` names `lagrange_admin_kit` in a comment only
- **WHEN** the gate step and the upgrade's pre-check run against the same ref
- **THEN** neither reports `phoenix_live_dashboard`

#### Scenario: a package without the prefix counts on both sides {#platform/FR-131/S2}
- **GIVEN** a product that declares `live_optimistic` and restates by `git:` a dependency only `live_optimistic` declares
- **WHEN** the gate step and the upgrade's pre-check run
- **THEN** both name that line, and both block

#### Scenario: both sides agree on any tree {#platform/FR-131/S3}
- **WHEN** the gate step and the upgrade's pre-check run over a generated product and framework at one ref
- **THEN** their findings are equal
