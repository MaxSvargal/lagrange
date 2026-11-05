## Context

`keep-model-data-in-region` made each binding state a jurisdiction and
made a deployment's residency filter bindings by it. It chose to stop
the boot on an unmapped region. That choice protects a deployment with
a residency, but it also stops every deployment without one. The same
change left the in-region adapter unpriced, so the cost limits of the
`:api` loop do not see it.

## Decisions

### D1. An unmapped region is "no jurisdiction", not an error

`Providers.jurisdiction/2` answers `{:ok, :unknown}` for a region
outside the map. `:unknown`, like `:global`, is in no residency's
allowed list, so `model-access/FR-064` already excludes it when a
residency is declared. `check_regions/1` turns into a boot warning
through `Logger.warning/1`, and `mix lagrange.doctor` lists the region.
A misspelled `OPENAI_COMPATIBLE_JURISDICTION` still stops the boot,
because the deployment named a jurisdiction on purpose and got it
wrong.

Alternatives: keep the boot stop and add every cloud region (rejected:
the list never ends, and each new region breaks a boot); stop the boot
only when a residency is declared (rejected: excluding the binding is
enough to keep the data in place, and the rest of the product still
works).

### D2. The price of an unpriced model

`Catalog.price/2` prices a model the catalog does not price from
`OPENAI_COMPATIBLE_USD_PER_MTOK` (two numbers, input and output, read in
the package's Config module). Without it, the call is priced at the
highest input and output prices in the catalog and marked
`cost_estimated: true` on the emitted turn. The estimate is deliberately
high: a budget that trips early is a recoverable annoyance, and a
budget that never trips is an unbounded charge.

### D3. The warning is the boot check's `:warn`

`check_regions/1` answers `{:warn, message}`, the outcome the platform's
boot checks already log through `Logger.warning/1` at `verify!/0` and
show as `:warn` in `mix lagrange.doctor`, so one check feeds both. The
binding of an unmapped region stays among the resolver's candidates
with jurisdiction `:unknown`; the residency filter keeps only candidates
whose jurisdiction an allowed list holds, so `:unknown` never passes it.
When the boot also fails, the error names the unmapped regions too.

## Reuse record

- `Lagrange.ModelAccess.Providers.jurisdiction/2` and `check_regions/1`.
- The residency filter of `model-access/FR-064` in the resolver.
- `Lagrange.ModelAccess.Catalog.price/2` and its `usd_per_mtok` rows.
- `over_budget?/1` and the cost fold in `Lagrange.ModelAccess.Api`.
- `mix lagrange.doctor` for the warning a person reads.
- The package's Config module for the new variable (`package_surface`).

## Enforcement

- The boot check's test runs with `AWS_REGION=ap-northeast-1` and no
  residency and expects a boot with one warning
  (`model-access/FR-063/S2`). The same region with a residency is
  expected to resolve to a different binding (`model-access/FR-063/S3`).
- The pricing test emits an adapter turn with no price set and checks
  the estimate and its mark (`model-access/FR-070/S2`). The budget test
  stops a run on its spending bound after one estimated call
  (`model-access/FR-070/S3`).

## Risks / Trade-offs

- **An estimated price overstates cost.** It only bounds spending.
  Metering keeps tokens, and `cost_estimated` tells a reader the figure
  is a ceiling.

## Open Questions

None.
