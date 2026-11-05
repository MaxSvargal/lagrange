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

The surface check SHALL NOT keep an own-package or product row for any
function, and SHALL NOT keep any row for a function of a public or
extension module. A public function of a public module that no other
package and no product names SHALL be reported once, with the module,
and SHALL NOT be stored as a baseline row. A function of an internal
module that nothing calls, or only tests call, keeps its `dead` or
`test-only` row.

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

## MODIFIED Requirements

### Requirement: `platform/FR-003` — a context is reached only through the modules it exports

Each context directory under `apps/axonn/lib/axonn`, and the top-level
modules taken together as the context `Axonn`, SHALL have one entry in
`ops/contexts.exs` that names its layer. A context's exports SHALL be its
modules whose moduledoc tier is `:public` or `:extension`
(`platform/FR-144`); no entry SHALL list exports.

A reference from one context, or from `axonn_web` or `axonn_admin`, to a
module of another context SHALL name an exported module. A reference
counts whether it is written as an alias, a multi-alias
(`alias Axonn.X.{A, B}`), a `Module.concat` over the name or an
`:"Elixir.Axonn..."` atom. A context's modules MAY name each other freely.

A violation SHALL fail the build and SHALL name the calling file and the
unexported module, so the author either names an exported module or tags
the target public in the same diff.

#### Scenario: a reference to an unexported module is reported {#platform/FR-003/S1}
- **WHEN** a module in one context names a module of another context whose tier is internal
- **THEN** the measure reports one violation naming the calling file and the target module
- **AND** the same reference from a module of the target context is not reported

#### Scenario: the tree has no violation {#platform/FR-003/S2}
- **WHEN** the measure runs over `apps/axonn/lib`, `apps/axonn_web/lib` and `apps/axonn_admin/lib`
- **THEN** it reports no violation

#### Scenario: the declaration covers every context and names only real modules {#platform/FR-003/S3}
- **WHEN** `ops/contexts.exs` is read
- **THEN** every directory under `apps/axonn/lib/axonn`, and `Axonn`, has exactly one entry with a layer
- **AND** no entry holds an `exports:` key, so it names no module

#### Scenario: every way of naming a module counts {#platform/FR-003/S4}
- **WHEN** a file names `Axonn.Design.Reference` through `alias Axonn.Design.{Reference, Page}`, `Module.concat([Axonn, Design, Reference])` or `:"Elixir.Axonn.Design.Reference"`
- **THEN** each form yields the full module name `Axonn.Design.Reference`

## REMOVED Requirements

### Requirement: `platform/FR-030` — a context's exports are generated where mechanical and listed only where used

**Reason**: no context lists exports any more (`platform/FR-003`), so a
listed export that is generated or unused has no subject, and a MODIFIED
block may not drop S3 and S4.
**Migration**: a context's exports are its public and extension tiers
(`platform/FR-144`); an Ash domain or resource reached from another
context carries a public tier, as `state-the-public-surface` tagged them.
An export nothing outside names is reported by `platform/FR-145` S2.

### Requirement: `platform/FR-031` — each context's listed exports have a ceiling that only goes down

**Reason**: there is no list to count; the ceiling file was a copy of the
`exports:` length.
**Migration**: the number of published modules is the number of public
and extension tiers, recorded in each package's `api.snapshot` and
changed only with a `### Breaking` entry when it falls.
