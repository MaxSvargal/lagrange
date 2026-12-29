## 1. The cheap hand-back

- [x] 1.1 Write `gates/FR-082/S1` to `S3` first in `packages/gatehouse/test/gatehouse/handback_cheap_test.exs` over a tmp repository with a bare remote and fixture checks whose fix texts are set; all red on the base, where `--cheap` does not exist. Then add the mode (design D1 to D3) to `Gatehouse.Handback` and its task, read the `cheap:` list, and set Lagrange's in `./.gatehouse.exs`. Verify the file and `packages/gatehouse/test/gatehouse/handback_test.exs`. Fault-injection plan: stop after the first red check; S1 finds one fix. Second: run the checks on the lane's own head instead of the merge; S2 passes a red merge. Third: start the default prepush command; S3 records a heavy command. Oracle: a command that runs nothing passes S3 and fails S1. {tokens: 60000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex:285 -- only the first red is printed
  Caught-by: packages/gatehouse/test/gatehouse/handback_cheap_test.exs:73 -- "gates/FR-082/S1 every red is printed with its fix"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex:273 -- the checks run on the lane's own head, not on the merge
  Caught-by: packages/gatehouse/test/gatehouse/handback_cheap_test.exs:86 -- "gates/FR-082/S2 a landing the lane never fetched is judged with it"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex:267 -- `--cheap` starts the whole hand-back
  Caught-by: packages/gatehouse/test/gatehouse/handback_cheap_test.exs:103 -- "gates/FR-082/S3 a green run starts the static steps alone and is recorded"

## 2. The push

- [x] 2.1 Write `gates/FR-083/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs`; S1 is red on the base, where the push reads the `precommit` verdict only. Then add the check after the green verdict in `Gatehouse.OpenSpec.LanePush` (design D3). Verify the file. Fault-injection plan: accept any base in the row; S2 pushes. Second: skip the fetch and use the local ref; S2's variant with a fetched base B pushes. Oracle: a push that always refuses passes S1 and S2 and fails S3. {tokens: 35000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:113 -- any base in the row is accepted
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs:187 -- "gates/FR-083/S2 a base that moved makes the cheap verdict stale"
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex:79 -- the local ref is read with no fetch
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_test.exs:187 -- "gates/FR-083/S2 a base that moved makes the cheap verdict stale"

## 3. The prompts

- [x] 3.1 Edit the gate section and the spec-edit bullet of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, its `references/handback.md`, the brief fields of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/lanes.md` and the reviewer's `references/checks.md` so that each names `mix gatehouse.handback --cheap` and none names a second list of checks; the lane protocol says it is required before `mix gatehouse.lane.push`. Verify with a test in `packages/gatehouse_openspec/test/claude_plugin/lane_push_skill_test.exs` that fails when a skill names `mix gatehouse.openspec.check` as the lane's check. Fault-injection plan: put the old bullet back; the test fails. Oracle: a skill that names neither command passes the first half and fails on the required line. {tokens: 20000}
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md -- the old `mix gatehouse.openspec.check` bullet is back
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_push_skill_test.exs:45 -- "the skills name the cheap hand-back as the lane's checks, and no list of their own"

## 4. Gates

- [ ] 4.1 Run `openspec validate hold-a-lanes-push-on-the-cheap-checks-of-its-merge --strict`, `mix openspec.check` and the lane gate. {no-behavior: gate runs} {tokens: 3000} {tier: standard}
