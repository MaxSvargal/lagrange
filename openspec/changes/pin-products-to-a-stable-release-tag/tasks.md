## 1. The tag

- [ ] 1.1 Add `mix lagrange.release.tag`, refusing without a green prepush and a green canary for all three products at the tree, and annotating the tag with both results. Verify: a test over a stub gate ledger and stub canary lines, one case per missing proof.
- [ ] 1.2 Make the canary print the tree sha it built. Verify: the canary test asserts the sha in each product's line.

## 2. The pin

- [ ] 2.1 Add a precommit step for products that fails when the `ref:` of the root `mix.exs` Lagrange entry, read from the source and inside `lagrange_source/1` when present, is neither a `stable-*` tag nor a commit that is `green`, or an ancestor of `green`, on the platform's mirror (SCR-002), naming the newest tag and the `green` commit. Verify: fixture `mix.exs` files with `branch: "main"`, with a tag, with a commit that is an ancestor of a fixture `green` ref, with a commit that is not, and with `lagrange_source(git: URL, ref: TAG)` under `LAGRANGE_PATH` set; the first and fourth fail, the others pass.
- [ ] 2.2 Move a product to a tag by `mix lagrange.upgrade TAG`, in one commit holding the pin, the lock and the upgraders' edits between the two tags. Verify: a fixture product's move between two tags with no upgrader touches only `mix.exs` and `mix.lock`, and a revert of the commit restores the old tag's lock.

## 3. A tag that breaks

- [ ] 3.1 Document the `blocking` intake path in the orchestrator skill. Verify: the skill test finds the step. {no-behavior: skill text} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate pin-products-to-a-stable-release-tag --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
