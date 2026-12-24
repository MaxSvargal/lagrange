## 1. Drafts as triggers

- [x] 1.1 Write `coding-loop/FR-593/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_draft_rule_test.exs` with `Lagrange.Loop.Test.StewardCase` and a fixture tree of two changes; both are red on the base, where no `draft` row exists. Then add the `draft` rows of design D1 to the pass's triggers in `Lagrange.Loop.Steward`. Oracle: a row id without the hash fails S1's third pass; a row appended to the stream fails S2. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_draft_rule_test.exs test/lagrange/loop/steward_policy_test.exs` green, S1 and S2 red on the base.

## 2. The rule

- [x] 2.1 After 1.1, add `Gatehouse.OpenSpec.Related.score/3` (design D4) with a unit test in `packages/gatehouse_openspec/test/gatehouse/open_spec/related_test.exs` that the score of an entry equals the number `rank/3` prints for it. Oracle: a score without the `sqrt(length)` division differs from the printed rank on the fixture. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/related_test.exs` green.
- [x] 2.2 After 2.1, write `coding-loop/FR-594/S1` to `S3` first in `steward_draft_rule_test.exs`, then add the four tests of design D2, the escalation of D3 and the trailer of D5 to `Lagrange.Loop.Steward` and `Lagrange.Loop.Steward.HostActions`, and the `duplicate_ratio` limit to the example policy. Oracle: a questions test that accepts any body starting with `None` passes `q` when its body is "None blocking. Noted for the person: ..."; a check that returns `{:error, _}` on a refusal retries `v` on the second pass. {tokens: 120000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_draft_rule_test.exs test/lagrange/loop/steward_identity_test.exs test/lagrange/loop/steward_shadow_test.exs` green, S1 to S3 red on the base.

## 3. Figures and gates

- [ ] 3.1 Before the policy entry is added on the host, run the four tests in a shadow pass over every open Lagrange draft, record how many pass, which test stops the rest, the duplicate scores of the known duplicate pairs and the time per draft under this task and in `docs/agents/measurements.md` as `MEASURED <date>`, and count the tooling and process drafts the orchestrator approved by hand in the 14 days before. Set the default `duplicate_ratio` from the figures if 0.6 misses a known pair. Verify: the figures and the commands are written here. {tokens: 20000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate approve-a-tooling-draft-by-a-fixed-rule --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
