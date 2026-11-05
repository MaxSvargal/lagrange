## Context

See proposal.md, Why. The cut follows the graph, not a taste: every web_kit
file that names `Lagrange.Engine` is under `lagrange_web/shell/`, and the
two files that name billing and storage are controllers a product mounts
only when it uses those packages. Layers come from ADR 0008 and
`ops/layers.exs`; a package may name layers below it, never above.

## Decisions

### D1. The studio is a package above the core, not a mode of the web kit

`lagrange_studio` depends on web_kit, engine, kernel, billing, storage and
admin_kit. Nothing in the core depends on it. Alternatives: compile the
shell behind `Code.ensure_loaded?(Lagrange.Engine)` guards inside web_kit
(rejected: 15 files and about 20k lines of conditional compilation, and the
api snapshot would still list the studio as web_kit's surface); move the
shell back into Axonn (rejected: the loop is the studio's second consumer,
and principle XIII rule 7 lets shared code stay when a second consumer is
planned in an open change).

### D2. What stays in the web kit

A module stays when a product with AI off uses it: `Shell.Router`
(`shell_pipelines/1`, `lagrange_routes/1`, `lagrange_screens/1`),
`Shell.CoreComponents`, `Shell.Layout`, `Shell.UI` and the settings
pages that name no engine module. The script that decides is the
reference graph: a module that names `Lagrange.Engine`, `Lagrange.Billing`
or `Lagrange.Storage`, or is named only by such modules, moves. The task
prints the list before it moves anything, and the list is the review
artifact.

### D3. Optional edges for one controller each

`lagrange_billing` and `lagrange_storage` become `optional: true` in the
web kit's `mix.exs`, and each controller module body is wrapped in
`if Code.ensure_loaded?(...)`, the pattern Elixir libraries use for an
optional dependency (Phoenix does it for Jason). The router macro mounts
a route only when its controller is compiled. Alternative: move each
controller into its package (rejected: billing and storage would gain a
Phoenix dependency for one controller).

### D4. Names move to `LagrangeStudio.*` once

A package's namespace follows its name (`remove-confusing-names`, its
namespace gate). The upgrader's existing module-rename step
(`platform/FR-075`) rewrites each moved name in a product, so Axonn's
diff is mechanical. Keeping `LagrangeWeb.Shell.*` in a second package was
rejected: two packages defining one namespace is the confusion the gate
exists to stop.

### D4a. The live agent feed moves with the studio

`LagrangeAdminWeb.AtlasLive.Feed` is the GenServer behind `/agents/live`
(`admin-console/FR-027`); a product starts it as a child (Axonn's admin
application does). It reads the engine's live work, so it is a studio
module: it moves to `LagrangeStudio.AtlasLive.Feed` with `atlas_live/`,
and the upgrader's rename step rewrites the child in the product's
application. A product without the studio starts no feed.

### D4b. A `studio` capability

The studio gets its own capability, `studio`, with `studio/FR-001`
stating that it is one package a product adds or leaves out. The
config rule "name affected capabilities from openspec/specs/" is kept
in spirit: the capability is new because the package is new, as
`coding-loop` was for the loop. `generate-a-product-that-boots-from-its-declaration`
reads it to decide whether a generated product lists the studio.

### D5. Agent pages register like a product's page

`lagrange_admin_kit` already takes pages from a product through its page
declaration (`codemap.md`, admin_kit row). The studio registers its agent
pages the same way, so the admin kit needs no studio-specific code.

## Reuse record

- Mix optional dependencies and `Code.ensure_loaded?/1` for D3.
- `Lagrange.Product.Upgrade` module-rename step (`platform/FR-075`) for D4.
- The admin kit's page declaration (`LagrangeAdminWeb` pages) for D5.
- `Gatehouse.Graph` references and `ops/layers.exs` for the move list and
  for enforcement; no new graph code.
- Boundary 0.10 (already in every package) as the compile-time check that
  web_kit names no studio module.
- Candidates rejected: an umbrella-level `mix xref graph --label runtime`
  report as the enforcement (it shows edges but does not fail on a
  direction); a feature-flag config key (a rule held as data, which the
  conventions refuse).

## Enforcement

- `platform/FR-142` is a fixture product test: it compiles a product that
  lists only web_kit and asserts no engine, billing or storage beam is in
  its build.
- `studio/FR-001` is a pair of fixture products, with and without the
  studio, in the studio's suite.
- `platform/FR-143` is the `layers` gate with `lagrange_studio` placed
  above the core in `ops/layers.exs`; a core file naming a studio module
  fails it.

## Risks / Trade-offs

- [Axonn churn] about 55 names and its admin mounts move. The upgrader
  rewrites them, and Axonn's pin moves once.
- [A module mis-sorted by D2] the list is reviewed before the move, and
  the fixture product of `platform/FR-142` fails if an engine name stays
  behind.
- [Compile-connected rows] web_kit's 49 rows over 38 (`pay-down-the-ratchet-rows`)
  mostly point at `Shell.Router`; the move changes them, so that change's
  task 3.2 runs after this one.

## Migration Plan

This change lands after `remove-confusing-names` (the namespace gate
D4 leans on) and `point-every-package-edge-downward` (which settles the
package edges the studio sits above), in that order. Create the
package, move modules by the D2 list, run the upgrader on
Reelsberry then Axonn, and drop the web kit's runtime engine edge last.
Rollback is the revert of the move commit; no data moves.

## Open Questions

None.
