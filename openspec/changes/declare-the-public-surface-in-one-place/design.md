## Context

`state-the-public-surface` made untagged mean internal and gave each
module a tier. The tier is now the truth, and the other declarations
are copies that can disagree. Boundary 0.10.4 is in every package and
can already refuse a cross-package call to a non-exported module at
compile time, which is the strongest place to refuse it.

## Decisions

### D1. Generate Boundary exports from tiers; keep Boundary

`Lagrange.Boundary.__using__/1` collects the modules under the boundary
that carry `tier: :public` or `tier: :extension` (read with
`Gatehouse.Graph.References.tiers/1` at compile time from the package's
files) and passes them as `exports:`. Alternatives: drop Boundary and
keep only the graph check (rejected: the graph check runs after commit,
Boundary refuses at the moment the agent compiles); keep hand-written
`exports:` beside tiers (rejected: the two disagree, which is the
problem). `Lagrange.Domain` already shows the pattern of wrapping
`use Boundary` (`lagrange_resource/lib/lagrange/domain.ex`).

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

### D4. One step, one compile

The new `surface` step compiles once with Boundary on, then runs layers,
`gatehouse.api --check` and registries over the same manifest. The
gate-step budget of `run-fewer-quieter-gates-within-a-budget` counts it
as one.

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

## Migration Plan

Land `Lagrange.Boundary` beside `use Boundary`, convert packages in D2
order, then delete the opt-out table, the contexts exports and the two
baseline classes, then merge the four steps.

## Open Questions

None.
