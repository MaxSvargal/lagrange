## 1. Behaviour

- [x] 1.1 Write `coding-loop/FR-10158/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs`, then add `Carried.loop_start/2`, which turns each landed commit carrying an open task into a note, never a refusal. {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex:260 -- a first cond arm refusing when the change's landed commits are not empty
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs:230 -- FR-10158/S1 and S2 (line 246) fail on the refusal
  Verify: `mix test test/gatehouse/open_spec/carried_test.exs` in `packages/gatehouse_openspec` green.
- [x] 1.2 Write `coding-loop/FR-10159/S1` in the same file, then split the hand-backs by `conflicts?/3` (text merge into `origin/main`, no merge driver): only those that can land refuse; the newest conflicting one is continued (`from`). {tokens: 30000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex:257 -- `Enum.split_with(branches, fn _ -> false end)` in place of `conflicts?/3`
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/carried_test.exs:264 -- FR-10159/S1 fails: the conflicting hand-backs refuse
  Verify: same file green.
- [x] 1.3 Write `coding-loop/FR-10158/S3` and `FR-10159/S2` in `packages/lagrange_loop/test/lagrange/loop/carried_start_test.exs`, then add `Runner.carry/3` (notes into `:notes`, the continued hand-back into `:from`, the reader's result into the preflight as `carry`) and refuse in `Preflight.carried/1` only on its refusals. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:180 -- `carry/3` keeps `opts[:from]` and drops the reader's notes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/carried_start_test.exs:24 -- FR-10158/S3 fails (prompt lacks the sha) and FR-10159/S2 (line 39) fails (the run does not start from the hand-back)
  Verify: `mix test test/lagrange/loop/carried_start_test.exs test/lagrange/loop/preflight_test.exs` in `packages/lagrange_loop` green.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate start-loop-runs-on-carried-work-instead-of-refusing --strict` and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
