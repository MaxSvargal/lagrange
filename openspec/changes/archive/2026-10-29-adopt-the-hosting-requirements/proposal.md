## Why

`lagrange_hosting` holds the code and the tests for thirteen requirements
whose text still lives in the product's specs: the dependency-fetch and
serve-wait steps, the Docker defaults, the prebuilt dependency set, the
publish seed and phase times, and the subdomain-label and route-set rules.
The product keeps thirteen duplicate tests only to grade them. The
requirements belong where the code is, so the product can drop the copies.

## What Changes

- New capability `hosting`: `agents/FR-490`, `agents/FR-491`,
  `sandbox/FR-109`, `sandbox/FR-111`, `sandbox/FR-253`, `sandbox/FR-257`.
- New capability `hosting-routing`: `routing/FR-034`, `FR-040`, `FR-041`,
  `FR-042`, `FR-043`, `FR-047`, `FR-049`.
- Every requirement keeps its id. The text is the product's, with product
  references and evidence lines dropped.
- The `lagrange_hosting` twins are tagged with the scenarios they grade.
  Four product tests with no twin are ported: the Docker defaults, the
  rename, concurrent allocation, and the deployment phase times.

## Non-Goals

- Changing hosting code. Every requirement already holds here.
- Removing the requirements from the product. The product's own change
  does that once its pin reaches this commit.

## Capabilities

### New Capabilities

- `hosting`: the `Lagrange.Hosting` domain's sandbox, build and publish
  behaviour.
- `hosting-routing`: the `Lagrange.Hosting.Routing` domain's labels,
  certificate gate and proxy route set.

### Modified Capabilities

None.

## Impact

- `openspec/specs/hosting/`, `openspec/specs/hosting-routing/`.
- Tests under `packages/lagrange_hosting/test/`: thirteen tagged, four new.
- `ops/baselines/unlinked_scenarios.baseline`: three `sandbox/FR-111`
  scenarios a product grades.

## Consumers

- `packages/lagrange_hosting/lib/lagrange/hosting/provision.ex` runs the
  Docker defaults; the product's publish path runs the rest today.
- Cost: spec text and four tests; no package code.
- Escape hatch: none needed; nothing here adds a primitive.
