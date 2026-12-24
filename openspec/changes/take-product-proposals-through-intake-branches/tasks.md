## 1. The shape of an intake branch

- [ ] 1.1 Add `Ops.Intake.check/1` returning `:ok` or the refusal for a branch tip: one change directory, no other path, `## Source` and `## Evidence` present, every figure under Evidence marked `MEASURED <date>`. Verify: a test over fixture trees, one per refusal and one accepting, graded by exit text.
- [ ] 1.2 Call it from the mirror's pre-push hook for refs under `refs/heads/intake/`. Verify: pushing a fixture branch with a Lagrange source file to a local bare repo is refused, and a clean one is accepted.

## 2. Triage

- [ ] 2.1 Add `mix lagrange.intake list|merge|decide`, where `decide` writes `## Decision` (approved, queued or rejected, the reason, the release tag) into the draft and commits it on the branch. Verify: a test over a fixture mirror, including a duplicate merge that keeps both evidence entries.
- [ ] 2.2 Sort `blocking` branches first in `list`. Verify: a fixture with one blocking and one older branch lists the blocking one first.
  Note (orchestrator, 2026-12-07): the old_names finding on `ops/test/intake_test.exs` is real. Lagrange tests never name a product: use `Lagrange.Config.product_slug/0` or a neutral fixture product such as `acme`; no `ops/baselines/old_names.tsv` row.
- [ ] 2.3 Add the triage step to the Lagrange orchestrator skill's start of session. Verify: the plugin test finds the step and `mix lagrange.intake list` in the skill text.

## 3. A loop raises its own

- [ ] 3.1 Count a repeated correction per product loop and, at N, write the intake draft with the correction ids as evidence. Verify: a test with N-1 and N corrections over the stub loop: no branch, then one branch, then no second branch for a further repeat.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate take-product-proposals-through-intake-branches --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Note (orchestrator, 2026-12-07): the old_names finding on `ops/test/intake_test.exs` is real. Lagrange tests never name a product: use `Lagrange.Config.product_slug/0` or a neutral fixture product such as `acme`; no `ops/baselines/old_names.tsv` row.
