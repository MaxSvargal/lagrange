## 1. The path

- [ ] 1.1 Correct the path of `testing/FR-001/S5` in this change's delta and in the delta of `select-tests-by-the-functions-they-reach`. {no-behavior: the text of a spec; the code and its test already name the live file} {tier: mechanical}
  Verify: `git grep -n "ops/lib/tier_lanes.ex" -- openspec/specs openspec/changes/select-tests-by-the-functions-they-reach/specs` finds nothing after the archive.
- [ ] 1.2 Run `mix openspec.check` on the archived tree; verify `spec refs` reports nothing. {no-behavior: the closing check} {tier: gate} {after: 1.1}
