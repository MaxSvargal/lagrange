## 1. The tag

- [ ] 1.1 Add `mix lagrange.release.tag`, refusing without a green prepush and a green canary for all three products at the tree, and annotating the tag with both results. Verify: a test over a stub gate ledger and stub canary lines, one case per missing proof.
- [ ] 1.2 Make the canary print the tree sha it built. Verify: the canary test asserts the sha in each product's line.

## 2. The pin

- [ ] 2.1 Add a precommit step for products that fails when the Lagrange dependency is not a `stable-*` tag, naming the newest tag. Verify: a fixture `mix.exs` with `branch: "main"` fails and one with a tag passes.
- [ ] 2.2 Write the move as one commit by `mix lagrange.pin.move TAG` changing the pin and lock only. Verify: a fixture product's diff touches only those two files.

## 3. A tag that breaks

- [ ] 3.1 Document the `blocking` intake path in the orchestrator skill. Verify: the skill test finds the step. {no-behavior: skill text}

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate pin-products-to-a-stable-release-tag --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
