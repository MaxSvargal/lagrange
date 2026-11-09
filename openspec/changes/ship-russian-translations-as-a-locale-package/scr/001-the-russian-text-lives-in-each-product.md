# SCR-001: the change assumes a shared locale repository that the owner does not want

Status: accepted

## Trigger

Signature: contradiction
Criterion: `platform/FR-210`, `platform/FR-211`, `engine/FR-590/S1` (contract.yaml); tasks 2.1 and 2.2
Iterations affected: 0 (raised before implementation)
Cost to date on this criterion: $0.00

## Current text

> **A locale package.** `lagrange_locale_ru`, in its own repository, holds
> the Russian catalogues of every Lagrange package, one directory per
> package, and the Russian example phrases of shipped prompts.

(proposal.md), and in the delta specs:

> #### Scenario: a product with the locale package reads Russian {#platform/FR-210/S1}
> - **GIVEN** a product depending on `lagrange_locale_ru` and listing its backend under `locales:`

> ### Requirement: `platform/FR-211` - a locale package is checked against Lagrange's templates
>
> A locale package SHALL declare the Lagrange version range it translates,

Tasks 2.1 ("Create the `lagrange_locale_ru` repository") and 2.2 ("Add
the dependency and `locales:` to RESHER, Axonn and Reelsberry").

## Why the loop cannot satisfy it

Tasks 2.1 and 2.2 need a new repository that no lane can create and
that has no owner. The owner was asked who owns the Russian text once
it leaves Lagrange and answered "in each product" (owner, 2026-11-05):
the framework ships the `.pot` templates and no Russian text, and each
product (Axonn, Reelsberry, RESHER) carries its own `ru` translations.
A shared `lagrange_locale_ru` then contradicts the decision, and every
requirement and scenario that names it describes a package that will
not exist.

## Fault layer

Spec

The mechanism (Lagrange's backends fall back to the backends a product
lists under `locales:`, design D1) is sound and stays. What changes is
where the listed backend lives: in the product, not in a shared
package.

## Proposed replacement

- `platform/FR-210`: title "a product adds a language by its own
  catalogues"; the body states that the locale backend a product lists
  is its own. S1's GIVEN: "a product whose own Gettext backend holds
  `ru` translations of Lagrange's messages and is listed under
  `locales:`"; S1's THEN: "from the product's own catalogues". S4's
  GIVEN and THEN likewise.
- `platform/FR-211`: title "a product's translations of Lagrange are
  checked against Lagrange's templates"; the check runs in the product
  against the `.pot` templates of the Lagrange version in its deps. S1
  and S2 name the product's catalogues.
- `engine/FR-590/S1`: "the Russian example phrases the product's own
  catalogue translates".
- Tasks 2.1 and 2.2 leave Lagrange's task list; what each product does
  becomes a handoff note per product.
- The contract's scenarios keep their ids; the web kit test file is
  named for what it tests, `test/lagrange_web/product_locale_test.exs`.

## Behavior change?

**YES**

No running code changes (nothing is implemented yet), but the
requirements promise a different artifact: no shared package, each
product's own catalogues, and a check that runs in each product.

## Blast radius

coupled
Capabilities affected: platform, engine

## Downstream regeneration required

- [x] contract.yaml (as `proposed/contract.yaml`: one test path)
- [x] specs/platform/spec.md
- [x] specs/engine/spec.md
- [x] tasks.md (notes added; task lines are a person's to rewrite)
- [ ] tests for `platform/FR-210/S1` to `S5`, `platform/FR-211/S1`, `S2`, `engine/FR-590/S1`, `S2` (not written yet; written to the new text)

## Alternatives considered

- Keep `lagrange_locale_ru` and let one product own it. Rejected by the
  owner's decision; it also ties two products' releases to a third's.
- Keep the `ru` catalogues in Lagrange under a standing allowlist entry.
  Rejected: the owner decided Lagrange holds no Russian text
  (`keep-repository-text-in-english`).
- Rename the change to match the new decision. Rejected: its id is
  named by `keep-repository-text-in-english`, `split-the-core-from-the-agent-studio`
  and two `.gatehouse.exs` reasons; renaming breaks those references for
  no reader gain.

## Decision

By: owner
Date: 2026-11-05
Rationale: Decided 2026-11-05: accepted as proposed. Authority: "in each product"
(owner, 2026-11-05, in chat), on where Russian interface translations
live: the framework ships the `.pot` templates and no Russian text, and
each product (Axonn, Reelsberry, RESHER) carries its own `ru`
translations. Applied to `specs/platform/spec.md` (`platform/FR-210`,
`platform/FR-211`), `specs/engine/spec.md` (`engine/FR-590/S1`),
`proposal.md`, `design.md` (D2, D3, D5, D6), `tasks.md` (notes on 2.1,
2.2 and 3.1, and a handoff section per product) and
`proposed/contract.yaml`. The `.gatehouse.exs` entries task 3.1 drops
need no replacement: no Lagrange file will hold Russian, so no new
`text: [allow:]` entry is needed for a locale package.
