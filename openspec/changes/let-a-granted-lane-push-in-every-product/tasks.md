## 1. The protocol

- [ ] 1.1 Write `coding-loop/FR-518/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/lane_push_skill_test.exs`; red on the base, whose skill names no grant. Then add the grant paragraph and the hand form of design D1 to `lagrange-lane-protocol/SKILL.md` and `references/handback.md`, and the brief line to `lagrange-orchestrator/references/lanes.md`. Verify S1, S2 and `coding-loop/FR-496/S1`, `S2`. Oracle: a skill that drops "never a force" or allows `origin` fails S1. {no-behavior: skill text; the oracle is the text test} {tier: standard}

## 2. The upgrade

- [ ] 2.1 Write `coding-loop/FR-519/S1` and `S2` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs` on a fixture product with a `.gatehouse/skills.json` record; S1 red on the base, which leaves the stale copy. Then add the reinstall step of design D2 to `Mix.Tasks.Lagrange.Upgrade.finish/4`. Verify S1, S2 and the existing upgrade tests. Oracle: a step that overwrites without reading the record replaces the edited file in S2. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate let-a-granted-lane-push-in-every-product --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
