## 1. Citations

- [x] 1.1 Write `verification/FR-1018/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/citations_test.exs` over a fixture repository with an extensionless tracked `ops/bin/run-gate`; red on the base, whose pattern never matches the path. Then widen the pattern by design D4. Verify the file's tests (S1 to S5). Oracle: a pattern that takes any backticked `word:digits` matches `S1:2` in a fixture design and fails S5's sibling assertion that `S1:2` is not a citation. {tokens: 15000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex -- the path group without its extensionless branch
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/citations_test.exs:88 -- "an extensionless path is resolved"

## 2. Forward review

- [x] 2.1 Add the `## Forward review` section of design D1 to `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/templates/design.md`: the headings Related changes, Options, Load and time budget, Complexity, Resource bounds, Recursion and re-entry, Failure and degraded mode, Security and tenancy, Public interface, Observability, Second and third step, and Grounding, each with a one-line prompt comment, Grounding's beginning `Optional`. {no-behavior: template text} Verify `openspec instructions design --change answer-forward-questions-before-approval --json` prints the section in `template`. {tokens: 6000}
- [x] 2.2 After 2.1, write `verification/FR-1304/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/forward_review_test.exs` over fixture trees whose schema directory holds the template of 2.1, passing `since:` as `citations_test.exs` does; red on the base, which has no check. Then add `Gatehouse.OpenSpec.ForwardReview` by design D2, sharing `since` and `covered?` with `Citations`, and add it to the `openspec.check` list in `ops/lib/gates.ex` beside `citations`. Verify S1 to S5 and `mix gatehouse.step "forward review" --all` on this tree. Oracle: a check that strips no HTML comments passes a heading whose body is only the template's prompt, which S1's sibling assertion fails. {tokens: 25000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/forward_review.ex -- HTML comments were not stripped from an answer
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/forward_review_test.exs:64 -- "a missing heading fails naming the change and the heading"
- [x] 2.3 After 2.1, add the seven checklist lines of design D5 to step 2 of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/SKILL.md`. {no-behavior: skill text} Verify `mix test ops/test/skill_names_test.exs` and `mix gatehouse.step prompt_names`. {tokens: 5000}

## 3. Related open work

- [x] 3.1 Write `verification/FR-1306/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/related_test.exs` over fixture trees; red on the base, which has no task. Then add `Gatehouse.OpenSpec.Related` and `mix gatehouse.openspec.related` by design D6, at most 150 lines together. Verify S1 to S3, and time `mix gatehouse.openspec.related "warm slot pool"` warm on this tree against the 3 s budget of the design's Load and time budget, written with `MEASURED <date>` in `docs/agents/measurements.md`. Oracle: scoring by raw term counts without the inverse document frequency ranks the `gate` entries over the `tenancy` change and fails S2. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/related.ex -- the score used raw term counts without the inverse document frequency
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/related_test.exs:45 -- "a rare term outranks a common one"
- [x] 3.2 After 3.1, write the "Before drafting" paragraph of design D7 into the `proposal` instruction of `packages/gatehouse_openspec/priv/openspec/schemas/lagrange/schema.yaml`, and its bullet into `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`. {no-behavior: instruction and skill text} Verify `openspec instructions proposal --change answer-forward-questions-before-approval --json` prints the paragraph, and `mix test ops/test/skill_names_test.exs` and `mix gatehouse.step prompt_names` pass. {tokens: 6000}

## 4. At commit

- [x] 4.1 After 2.2, write `verification/FR-1305/S1` and `S2` first in `ops/test/proposal_checks_step_test.exs` over `Ops.Gates.list(:precommit)` and a fixture diff; red on the base, where no precommit step has these paths. Then add the `proposal checks` step of design D3 to `list(:precommit)` in `ops/lib/gates.ex` with class `:reads`. Verify S1 and S2, `mix gatehouse.brief --gates` lists the step, and `mix gates.check` passes. Oracle: a step with no `paths:` runs on S2's source-only diff and fails S2. {tokens: 15000}
  Fault-injection: ops/lib/gates.ex -- the `proposal checks` step without its `paths:`
  Caught-by: ops/test/proposal_checks_step_test.exs:18 -- "a source-only diff skips the step"

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate answer-forward-questions-before-approval --strict`, and count the lines added with `git diff --stat` against the base, within the proposal's budget of 400. Verify that each exits 0. {tokens: 15000}
