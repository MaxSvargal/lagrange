## ADDED Requirements

### Requirement: `platform/FR-105` — a product does not manage the platform's dependencies

A product's `mix.exs` files SHALL NOT declare a dependency that a Lagrange package it uses declares with `git:`, `github:`, `path:` or `override: true`, and SHALL NOT set `override: true` on any dependency such a package declares. The product's gate SHALL refuse each such declaration, naming the file, the line, the dependency and the package that declares it. `mix lagrange.upgrade` SHALL report each one before it moves the pin, and SHALL then leave the pin, `mix.lock` and every other file unchanged.

#### Scenario: a restated platform pin is refused {#platform/FR-105/S1}
- **WHEN** the gate runs on a product whose app `mix.exs` declares `ex_sandbox` from GitHub at a ref with `override: true`, and a Lagrange package it uses declares `ex_sandbox` from GitHub
- **THEN** the gate fails naming that file and line, `ex_sandbox` and the declaring package

#### Scenario: a hex dependency the platform also uses stands {#platform/FR-105/S2}
- **WHEN** the gate runs on a product that declares `jason` with a version requirement, and a Lagrange package declares `jason` with a version requirement only
- **THEN** the gate reports nothing for `jason`

#### Scenario: an override of a platform hex dependency is refused {#platform/FR-105/S3}
- **WHEN** the gate runs on a product that declares `ash_sandbox` with `override: true`, and a Lagrange package declares `ash_sandbox` by version
- **THEN** the gate fails naming that file and line, `ash_sandbox` and the declaring package

#### Scenario: the upgrade reports before it pins {#platform/FR-105/S4}
- **GIVEN** a product that declares `ex_sandbox` and `muontrap`, which Lagrange's packages at the new ref declare by git and by path
- **WHEN** `mix lagrange.upgrade <ref>` runs
- **THEN** it names both declarations by file and line and exits non-zero before fetching dependencies, the Lagrange pin, `mix.lock` and every file are unchanged, and the output carries no "Dependencies have diverged"
