## Why

Nobody can say what a product may name. `Gatehouse.Graph.References` gives an untagged module with a text moduledoc `:public`, so about 1,000 modules count as promised and only 86 files say so on purpose. `testing/FR-293` therefore undercounts. Axonn's ceiling says 169 internal references, while its app code names 492 distinct framework names, about 375 of them untagged. Reelsberry names 24.

The run API shows the cost. A product can start a run through `AgentRuns.start_run/3` or `Engine.start_run`, and 97 names across `Pipeline` and `Pipelines` look public. Flipping the default without a facade would just move Axonn's 375 names into a ceiling.

Depends on: nothing here, though it lands after `stop-the-gates-reporting-green` so its gates can be believed.

## What Changes

- **Untagged means internal.** A module is public or extension only when it says so. Modules products name are tagged first. **BREAKING** for a product naming an untagged module.
- **One run facade.** `Lagrange.Engine.Port.AgentRuns` starts and signals a run and answers with one error shape. `Pipeline` and `Pipelines` go internal apart from the reads products use. **BREAKING**, with an upgrader for call sites.
- **`--surface` lists the promise.** `mix gatehouse.tier --surface` prints what a product may name, by package.
- **The ceiling tells the truth.** Each product's internal-reference ceiling is reset once to the real count, and from then on only falls.

- **The web edge and the host allocator are tagged.** `LagrangeWeb`, `LagrangeAdminWeb` and `Lagrange.Hosting.Routing.Allocate` get `tier: :public`, and `LagrangeWeb.Journey.RunHost` joins the `api.snapshot`, since products name them (added 2026-11-08).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: what counts as the public surface, and how a tier flip lands.
- `engine`: the run facade and its error shape.

## Impact

- `gatehouse`: `graph/references.ex:226-236`, `tier.ex`, `Gatehouse.Api`.
- `lagrange_engine`: new facade, tags on `Pipeline`, `Pipelines`, `AgentRuns`, `api.snapshot`.
- Tags in every package holding an `api.snapshot`, and each package's changelog.
- Axonn and Reelsberry: call sites, through the upgrader, and `internal-framework-references.ceiling`.

## Non-Goals

- Taking Axonn's references to 0. They fall from the true count over time.
- Splitting the engine package, or shrinking its 177 defined functions.
- A shared error type across every package. Six Splode modules, three exceptions and about 430 `{:error, :atom}` returns stay. Only the new facade gets the shape.
- Versioning rules for the surface, which are `version-the-public-surface`.
- Moving test code out of `lib`, which is `take-test-code-out-of-lib`.

## Consumers

- `apps/axonn` and `apps/axonn_web` in Axonn, which name 11 `Pipeline`, 8 `Pipelines`, 59 `Engine` and 7 `AgentRuns` modules or functions.
  Cost: the upgrader rewrites run calls, and its ceiling jumps once to the true count of about 375.
  Escape hatch: an internal reference still passes under the ceiling, and a needed module can be promoted by a tag.
- `apps/reelsberry` in Reelsberry, which names 24 modules and only `Engine.get_artifact!` from the run API.
  Cost: a handful of promoted tags and no call change.
  Escape hatch: the same ceiling.
