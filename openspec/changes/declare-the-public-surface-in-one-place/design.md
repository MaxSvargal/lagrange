## Context

`state-the-public-surface` made untagged mean internal and gave each
module a tier. The tier is now the truth, and the other declarations
are copies that can disagree. Boundary 0.10.4 is in every package and
can already refuse a cross-package call to a non-exported module at
compile time, which is the strongest place to refuse it.

## Decisions

### D1. Generate Boundary exports from tiers; keep Boundary

`Lagrange.Boundary.__using__/1` collects the modules under the boundary
that carry `tier: :public` or `tier: :extension` and passes them as
`exports:`. The tiers are read at compile time by `Lagrange.Resource`
(`lagrange_resource`), from the package's source files, not its beams.
Gatehouse reads the same data at test time through
`Gatehouse.Graph.References.tiers/1`. `lagrange_resource` pulls
`gatehouse` only in `:test` (`packages/lagrange_resource/mix.exs:65`), so
a compile-time call into Gatehouse would break every dev and prod
compile; one reader per side, both over the moduledoc `tier:` keyword,
keeps the data in one place (the moduledoc) without a runtime edge.
Alternatives: drop Boundary and keep only the graph check (rejected: the
graph check runs after commit, Boundary refuses at the moment the agent
compiles); keep hand-written `exports:` beside tiers (rejected: the two
disagree, which is the problem). `Lagrange.Domain` already shows the
pattern of wrapping `use Boundary`
(`lagrange_resource/lib/lagrange/domain.ex`).

### D2. Opt-outs become tier fixes, package by package

Each of the 98 files is fixed by one of: a correct tier on the callee, a
`deps:` edge on the caller's boundary, or a move. The order is the
opt-out table's rows from smallest to largest, so each commit stays
green. `lagrange_resource` (13) and `lagrange_engine`, `lagrange_model_access`
(8 each) go last.

### D3. Surface baseline keeps only facts tiers cannot express

`own-package` and `product` rows record "public by accident". After D1 a
function is surface only when its module is public; an unused public
function is reported, not stored. `env`, `option`, `data`, `dead` and
`test-only` describe other facts and stay.

Built as: a function of a public or extension module is surface and is
never a row; when no other package and no product names it (classes
`own-package`, `test-only`, `dead`), the step reports one `unused:` line
per module, listing its functions, and passes. A function of any other
module is not surface: only its `dead` and `test-only` classes are rows,
since the tree alone shows that nothing calls it (a product may not name
an internal module). `own-package` and `product` are never rows, so a
`product` class no longer survives from a recorded row when no product
checkout is read: it is judged from the tree. The `unhidden` failure of
`testing/FR-305` S2 goes with the `own-package` class. `FR-145`'s text
was tightened to say this, after the first draft's "no row for an
internal module's function" contradicted `dead` rows staying.

Measured on this tree (MEASURED 2026-11-05, no product checkout): of
the public-module functions, 932 are `own-package`, 148 `dead` and 108
`test-only`, all now reported, not stored.

### D4. One step, one compile; `layers` stays its own step

The new `surface` step compiles once with Boundary on, then runs
`gatehouse.api --check`, the package surface and the registries over the
same manifest, replacing `boundary.packages`, `package_surface` and
`registries`. The gate-step budget of
`run-fewer-quieter-gates-within-a-budget` counts it as one.

`layers` stays a prepush step of its own. It runs `ops.layers check` and
`gatehouse.compile_connected`, and `split-the-core-by-what-it-is` task 2.1
cites `layers` as its oracle; folding it in would need a test proving
each of its checks still fires inside `surface`, for no fewer places to
edit. So the metric "surface gate steps: 4 to 1" becomes 4 to 2.

The layer rule over package `mix.exs` edges
(`point-every-package-edge-downward` D3) is a rule of the `layers` step:
`Ops.Layers` reads each package's `deps/0` through `Gatehouse.Graph`,
skips `only: :test` edges, and fails an edge from a package to one of a
higher layer, naming both. No second step is added for it, and `surface`
does not run it.

### D5. `ops/contexts.exs` exports wait for the products' tiers

Task 2.2's last step, deleting `exports:` from `ops/contexts.exs`, is not
done in the lane that built 2.1 and the baseline rewrite. Four readers use
those lists: `Ops.Layers` (`ops/lib/layers.ex`), `Gatehouse.Graph` and
`Gatehouse.Graph.Contexts` (the `platform/FR-003`, `FR-030`, `FR-031`
check) and `Gatehouse.Brief`. `Gatehouse.Graph` also runs in Axonn and
Reelsberry against their own contexts files, whose modules carry no
tiers until `state-the-public-surface` task 4.2 (an owner task in those
repos). Switching the graph to tiers before then would turn every
cross-context reference in both products into a violation. The step
lands with 1.x, after 4.2, and the modified `FR-003` and `FR-047` take
effect then.

## Reuse record

- `boundary` 0.10.4 (already locked): exports and compile-time check.
- `Gatehouse.Graph.References.tiers/1`: the tier reader, reused as is.
- `Lagrange.Domain`'s `use Boundary` wrapper as the pattern for
  `Lagrange.Boundary`.
- `mix gatehouse.api --write` for the snapshot; no new writer.
- Rejected: `mix xref` callers as the surface check (no tier notion);
  a second snapshot file for exports (a copy again).

## Enforcement

- `platform/FR-144`: Boundary at compile time, plus the `surface` step
  failing on any `check: [in: false` text in a package `lib` file.
- `platform/FR-003`, `FR-030`, `FR-031` and `verification/FR-047`
  stop reading `exports:` from `ops/contexts.exs`; the modified deltas
  name the tiers as the source. `testing/FR-305` loses the stored
  `own-package` and `product` classes.
- `platform/FR-145`: the surface check's writer refuses `own-package`
  and `product` classes.
- `platform/FR-146`: the surface step joins declared products' names
  (the products registry) with each package's snapshot.

## Risks / Trade-offs

- [Compile order] a tier read at compile time needs the package's files,
  not its beams; `tiers/1` reads source, so no cycle.
- [98 fixes in one change] D2 keeps each package its own commit, and the
  change can stop between packages with the gate green.
- [Axonn names an internal module] the tier flip already counted those;
  Boundary refuses only inside the framework, since products compile
  apart from it.

- [Product-called functions read as dead] about 80 former `product`
  rows are functions of untagged modules that a product calls (the tier
  flip's debt); with no checkout read they class `dead` and became
  `dead` rows. `Gatehouse.Maintain.Delete.dead/1` now deletes nothing
  unless a product checkout was read, so a maintenance pass cannot
  delete them; tagging those modules public (debt 32) clears the rows.
- [Report volume] about 1,190 functions of public modules are reported
  as `unused:` lines, one line per module, on every surface run; they
  are reported, never failing.

## Migration Plan

Land `Lagrange.Boundary` beside `use Boundary`, convert packages in D2
order, then delete the opt-out table, the contexts exports and the two
baseline classes, then merge the four steps.

## Open Questions

None.
