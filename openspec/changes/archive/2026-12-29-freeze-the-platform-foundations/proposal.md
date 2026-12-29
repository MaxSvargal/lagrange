## Why

Four things the platform stands on move under it. Lagrange pins ex_sandbox at `1bd29983`, a commit on the `sandbox-gateway` branch only; a release cut from ex_sandbox's `main` dropped `ExSandbox.Mechanism.Gateway`, and two tags cut there, `v1.10.0` and `v1.11.0`, lacked the gateway entirely and were deleted. The pinned ref sits in no release tag (`git tag --contains 1bd29983` in a fresh fetch of ex_sandbox prints nothing; its tags run `v1.0.0` to `v1.9.0`). Thirteen of the last 60 merges into Lagrange's `main` touched a package `CHANGELOG.md`, and this week's landings resolved its `## Unreleased` conflicts by hand. Axonn's promotion ledger names Lagrange test files by path, so a platform cleanup that deleted them broke the product. And 119 citations of the `sandbox` namespace in package code point at requirements no Lagrange spec holds, so the cited-ids ceiling keeps a row for them.

## What Changes

- **A git pin sits on its release line.** A gate reads each git-pinned dependency's ref and fails when no branch the pin's row names holds it. ex_sandbox's row names `sandbox-gateway` as debt with an owner and an end date until ex_sandbox's `main` holds the gateway mechanism, then names `main`.
- **A git pin sits in a release tag.** The same gate fails a ref that no release tag of the dependency holds, so a pin cannot rest on an untagged commit and a tag that lacks the pinned code does not count. ex_sandbox's row carries this as debt with the branch debt, until its release is tagged.
- **ex_sandbox merges `sandbox-gateway` into `main`** and cuts a release from it. That work lands in FoundryStack/ex_sandbox; this change states the consumer's requirement and moves the pin.
- **Changelog entries merge without a hand edit.** A package changelog's unreleased entries from two branches merge, both kept, and the changelog's readers see the result unchanged.
- **A promotion ledger row that points outside its repository names a scenario id**, not a path. Lagrange checks that each id its specs hold is keyed by a live test, so a moved or renamed test file breaks no product.
- **The `sandbox` requirements Lagrange code cites move into the `hosting` spec**, with their ids. The `sandbox` row leaves `ops/baselines/cited_ids.tsv`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: where a git-pinned dependency's ref must live, on a branch and in a release tag.
- `testing`: changelog merges, promotion ledger references and the cited-ids ceiling.
- `hosting`: adopts, unchanged and with their ids, the 46 `sandbox` requirements Lagrange code cites from Axonn's `sandbox` (29) and `sandbox-deployments` (17) specs at `13b01a9ef`. The one id only Axonn's derived contract held, `sandbox/FR-232`, is no requirement anywhere; its citation leaves `Lagrange.Hosting.ApplicationSecret`'s `declare` description, whose text stays.

## Impact

- `gatehouse`: a `git_pins` step; `Gatehouse.OpenSpec.PromotedPointers` (id rows); `Gatehouse.OpenSpec.CitedIds` (no change, its row falls).
- `.gitattributes`, `ops/baselines/git_pins.tsv` (new), `ops/baselines/cited_ids.tsv`.
- `packages/lagrange_browser`, `lagrange_hosting`, `lagrange_model_access` `mix.exs`: the ex_sandbox ref moves to the release tag.
- FoundryStack/ex_sandbox: the merge and release.
- Products: Axonn's `openspec/promoted.tsv` rows that name `packages/` paths, and the adopted requirements in Axonn's `sandbox` and `sandbox-deployments` specs.

## Non-Goals

- Changing what any adopted requirement says. Adoption copies; amendments are their own changes.
- Collapsing the three package `mix.exs` files' restated ex_sandbox ref into one. Named here, not done.
- Other orphan namespaces in `cited_ids.tsv` (`agents` 704, `routing` 107, `studio` 96). Each gets its own adoption.
- Changelog fragments. Task 5.1's replay of 13 merges under the union driver found no duplicated or misplaced line, so none are added.

## Assumptions

- "Release branch" means a branch the dependency's maintainers release from. For ex_sandbox that is `main`; `sandbox-gateway` stands in as recorded debt.
- The adopted requirement text is Axonn's at `13b01a9ef`, the commit read for this proposal.
- The changelog evidence counts merges whose combined diff touches a changelog, a proxy for a hand-resolved conflict.

## Consumers

- Axonn: `openspec/promoted.tsv` names 231 `packages/...` Lagrange test paths in its `live` column today, and `openspec/specs/sandbox/spec.md` holds the requirements Lagrange cites.
- Reelsberry: takes the ex_sandbox ref and the changelog readers through its Lagrange pin.

Cost: one gate step and its TSV, an id form for ledger rows, a `.gitattributes` line.
Escape hatch: a pin row may name any branch, or waive the tag, with an owner and an end date; a ledger row inside its own repository may keep a path.
