## 1. The tag

- [ ] 1.1.1 Add `mix lagrange.release.tag`, cutting an annotated `stable-YYYY-MM-DD` tag at the tree only when the gate ledger holds a green prepush for that exact tree, and writing that result into the annotation. Verify: a test over a stub gate ledger, one case with no prepush for the tree, one with a red prepush, each refused with no tag made, and one green case whose tag annotation names the prepush result.
- [ ] 1.1.2 After 1.1.1, make `mix lagrange.release.tag` also refuse without a green canary line for each of RESHER, Axonn and Reelsberry at the tree, and add the three canary results to the annotation. Verify: a test over the stub ledger with a green prepush and stub canary lines, one case per missing or red product line, each refused with no tag made, and one case with all three green whose annotation names both proofs.
- [ ] 1.2 Make the canary print the tree sha it built. Verify: the canary test asserts the sha in each product's line.

## 2. The pin

- [ ] 2.1 Add a precommit step for products that fails when the Lagrange dependency is not a `stable-*` tag, naming the newest tag. Verify: a fixture `mix.exs` with `branch: "main"` fails and one with a tag passes.
- [ ] 2.2.1 Add `mix lagrange.pin.move TAG`, rewriting the product's Lagrange dependency in `mix.exs` to `tag: TAG` and updating that dependency's entry in `mix.lock`, with no other file written. Verify: on a fixture product, `mix.exs` names the tag, the lock entry names the tag's sha, and `git status --porcelain` lists only those two files.
- [ ] 2.2.2 After 2.2.1, make `mix lagrange.pin.move TAG` write the move as one commit of `mix.exs` and `mix.lock` only. Verify: on a fixture product with a third file also modified, the new commit's diff touches only those two files and the third file stays modified and uncommitted.

## 3. A tag that breaks

- [ ] 3.1 Document the `blocking` intake path in the orchestrator skill. Verify: the skill test finds the step. {no-behavior: skill text}

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate pin-products-to-a-stable-release-tag --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
