## 1. Register and check (`coding-loop/FR-1574`)

- [x] 1.1 Write `coding-loop/FR-1574/S1` to `S3` first in `packages/gatehouse/test/gatehouse/merge_drivers_clone_test.exs` over real repositories in a temp dir; all three are red on the base, which has no clone step and no check. Then add `Gatehouse.MergeDrivers.check/1` and the post-fetch call. Fault-injection plan: register a named list of three (caught by S1 and S3); check for the driver's name only, not its text (caught by S2); check after the merge (caught by S2). {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/merge_drivers_clone_test.exs` green (run on the check host).
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers.ex -- `register/2` sets every row but `record`; `check/2` asks only whether the key is set.
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex -- `fetch/1` goes on to the merges whatever the check says.
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers_clone_test.exs -- the first by S1 and S3, the other two by S2.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate register-every-merge-driver-in-train-and-loop-clones --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
