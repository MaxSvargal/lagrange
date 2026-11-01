## Why

The product archived three changes whose delta specs target capabilities this
repository owns, `deployment` and `model-access`. The product's specs no longer
hold those capabilities, so the requirements are in no living spec, while
`lagrange_host`, `gatehouse` and `lagrange_model_access` carry the code and cite
the ids. The text belongs where the code is.

## What Changes

- `deployment`: adopt `FR-075`, `FR-076`, `FR-077`, `FR-078` and `FR-086`, and
  take the escrow exception and `S3` into `FR-016`.
- `model-access`: adopt the kept-result metering as `FR-055` and the OpenAI
  transcription as `FR-056`, because `FR-054` here is already "a grant expires".
  `FR-046` says transcription returns text, with word timings where reported.
- Product paths and names read as the package's, and the citations of the
  transcription requirement move to `FR-056`.
- Existing tests are tagged with the scenarios they grade; the rest take rows in
  `ops/baselines/unlinked_scenarios.baseline`.

## Non-Goals

- Changing behaviour or writing new tests. `deployment/FR-077` and `FR-078` are
  adopted with their gaps recorded in design.md, not closed here.
- Adopting the requirements the product kept in its own capability:
  `deployment/FR-041`, `FR-042`, `FR-043` and `FR-085`.
- Removing anything from the product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: five requirements added, `FR-016` modified.
- `model-access`: two requirements added, `FR-046` modified.

## Impact

- `openspec/specs/deployment/`, `openspec/specs/model-access/`.
- Moduledocs and scenario tags under `packages/lagrange_model_access/` and
  `packages/lagrange_engine/test/`.
- `ops/baselines/unlinked_scenarios.baseline`, `ops/baselines/cited_ids.tsv`.

## Consumers

- A product's host data and `mix host.deploy` read the deployment requirements;
  `Lagrange.ModelAccess.Media.request/3` callers read the model-access ones.
- Cost: spec text and tags; no package behaviour.
- Escape hatch: none needed; nothing here adds a primitive.
