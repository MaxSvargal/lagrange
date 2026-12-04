## Why

Products depend on Lagrange `main`. A red or half-landed main reaches a product's loop, and the product's agents then spend runs on a failure that is not theirs. The canary reports after a push and only warns (`run-the-products-suites-in-the-canary`), so nothing stops the break from spreading. The owner decided on 2026-11-08 that products pin a tag and that a broken `main` never reaches a product loop.

## What Changes

- **Tags named `stable-YYYY-MM-DD`.** A product's Lagrange dependency pins one such tag, or a commit proved `green` (SCR-002), never `main`.
- **A tag is cut only on proof.** `mix lagrange.release.tag` refuses unless a `mix prepush` passed on the exact tree and the canary passed on RESHER, Axonn and Reelsberry at that tree. It records both results in the tag's annotation.
- **A product moves in its own commit.** Moving to a newer tag is one commit made by `mix lagrange.upgrade TAG`, so a revert returns the product to the old tag.
- **`main` never reaches a loop.** A product loop's checkout resolves Lagrange only to a `stable-*` tag or a commit proved `green` (SCR-002); a pin to a branch fails the product's precommit with the fix.
- **A tag that breaks a product.** The product's orchestrator opens a `blocking` intake branch (`take-product-proposals-through-intake-branches`) and stays on its old tag until the next tag fixes it.

## Non-Goals

- Semantic versions or hex releases. The tag marks a verified tree, not a promise about the API (`version-the-public-surface` owns that).
- Cutting tags on a schedule. A tag is cut when the Lagrange orchestrator decides, and only after the proof.
- Moving a product for it. The product's orchestrator does that.

## Impact

- `lagrange_ops`: a tag task and its refusal text; the canary reports the tree it ran at.
- A product's `mix.exs` and a precommit step that rejects a non-tag pin.
- The Lagrange `docs/agents` upgrade notes name the tag in each breaking entry.
- Capability: `testing`.

## Consumers

- `ops/lib/canary.ex`, whose result the new tag task (`ops/lib/release_tag.ex`) reads, run by the Lagrange orchestrator.
  Cost: a tag waits for a full prepush and three canary builds, about the time of one landing's gates (the prepush `affected` step took 2243 s, MEASURED 2026-11-07).
  Escape hatch: the owner may cut a tag by hand with a reason recorded in the decision log.
- RESHER, Axonn and Reelsberry `mix.exs`.
  Cost: a product sees platform fixes only at the next tag.
  Escape hatch: a product may pin a commit on a branch for one lane, which its precommit allows only on a lane branch and refuses on its `main`.
