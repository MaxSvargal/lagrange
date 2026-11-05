## ADDED Requirements

### Requirement: `platform/FR-144` - the moduledoc tier is the only export declaration

A package's Boundary exports SHALL be derived from the moduledoc tiers of
its modules, and the Boundary compile check SHALL be on for every package
module. No other file SHALL list a package's exports. A module from
another package that names an internal module SHALL fail compilation,
naming both modules.

#### Scenario: an internal module named across packages {#platform/FR-144/S1}
- **GIVEN** a web kit module that calls a function of a kernel module tagged `tier: :internal`
- **WHEN** the web kit compiles
- **THEN** compilation fails, naming the caller and the internal module

#### Scenario: publishing one module {#platform/FR-144/S2}
- **GIVEN** the internal kernel module of S1 whose tier is changed to `:public` and no other file is edited
- **WHEN** the web kit compiles and the surface step runs after the fixer
- **THEN** compilation passes, and the surface step passes with the module's row in the regenerated `api.snapshot`

#### Scenario: a switched-off boundary {#platform/FR-144/S3}
- **GIVEN** a package module whose `use Boundary` sets `check: [in: false, out: false]`
- **WHEN** the surface step runs
- **THEN** it fails, naming the file

### Requirement: `platform/FR-145` - an internal module's functions are not surface

The surface check SHALL NOT keep a row for a public function of an
internal module. A public function of a public module that no other
package and no product names SHALL be reported once, with the module,
and SHALL NOT be stored as a baseline row.

#### Scenario: a helper inside an internal module {#platform/FR-145/S1}
- **GIVEN** a public function of an internal kernel module called only from the kernel
- **WHEN** the surface step runs
- **THEN** it passes, and no `surface.baseline` row names the function

#### Scenario: a public function nobody calls {#platform/FR-145/S2}
- **GIVEN** a public function of a public module that no package, product or test names
- **WHEN** the surface step runs
- **THEN** it reports the function as unused and writes no baseline row

### Requirement: `platform/FR-146` - a package a product lists publishes its entry points

Each package a declared product or the product template lists SHALL
publish, by tier, every module that product or template names. A package
whose `api.snapshot` holds no module row while a declared product names
one of its modules SHALL fail the surface step, naming the package and
the module.

#### Scenario: a package that publishes nothing {#platform/FR-146/S1}
- **GIVEN** `live_optimistic` with no public module and a product template that names `LiveOptimistic`
- **WHEN** the surface step runs
- **THEN** it fails, naming `live_optimistic` and `LiveOptimistic`

#### Scenario: the entry module tagged {#platform/FR-146/S2}
- **GIVEN** `LiveOptimistic` tagged `tier: :public`
- **WHEN** the surface step runs
- **THEN** it passes, and `packages/live_optimistic/api.snapshot` holds a `module LiveOptimistic` row
