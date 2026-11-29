## ADDED Requirements

### Requirement: `hosting/FR-009` - a hosting product's release carries the sandbox boot file

`Lagrange.Hosting.Release.sandbox_boot/1`, a release step, SHALL write
`bin/start.boot`. The boot file SHALL start only `kernel` and `stdlib`,
and each of its code paths SHALL start with `$ROOT/lib/`, not
`$RELEASE_LIB/`. The step SHALL leave no `bin/start.script` or
`bin/start.rel` behind. `lagrange_hosting.install` SHALL add the step
after `:assemble` in the product's release, once. When it cannot find
the release's `steps:` list, it SHALL print a notice naming the step.

#### Scenario: the boot file starts the two base applications {#hosting/FR-009/S1}
- **GIVEN** a fixture product release assembled with the step
- **WHEN** `bin/start.boot` is read with `:erlang.binary_to_term/1`
- **THEN** its script loads only `kernel` and `stdlib` applications, every path starts with `$ROOT/lib/`, and `bin/start.script` and `bin/start.rel` do not exist

#### Scenario: the install step adds it once {#hosting/FR-009/S2}
- **GIVEN** a product whose root `mix.exs` release has `steps: [:assemble]`
- **WHEN** `mix lagrange_hosting.install` runs twice
- **THEN** the steps read `[:assemble, &Lagrange.Hosting.Release.sandbox_boot/1]`
