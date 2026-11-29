## 1. The merge names

- [x] 1.1 Write `coding-loop/FR-669/S1` and `S2` first in `ops/test/loop_rehearsal_merge_test.exs`, over a fixture repository where a lane changes `runner.ex` under `Change: c` and main changes `openspec/changes/m/`; S1 red while `names/4` at `:touched` names every path of `git diff --name-only HEAD`. Then drop, while `MERGE_HEAD` resolves, the tracked paths whose working version is `MERGE_HEAD`'s. Verify with `cd ops && mix test test/loop_rehearsal_merge_test.exs test/loop_rehearsal_scope_test.exs`. Fault-injection plan: keep every path of the `HEAD` diff; S1 names `m`. Oracle: a filter that drops every path main changed since the fork passes S1 and fails S2, whose `m` path differs from both sides. {tokens: 25000}
  Verify: `cd ops && mix test test/loop_rehearsal_merge_test.exs test/loop_rehearsal_scope_test.exs test/loop_rehearsal_own_changes_test.exs test/loop_rehearsal_pending_test.exs test/gates/loop_rehearsal_test.exs` gives 24 passed; before the change S1 was red, naming `rehearse m`.
  Verified 2026-11-25 (carried from `land/train-1121L-1122` 75ffa6b46 onto main 61469e52a): the five files 24 passed; on main S1 failed, naming `rehearse m`; the first fault failed S1 alone (ops/test/loop_rehearsal_merge_test.exs:55) and the oracle mutant failed S2 alone (:64).
  Fault-injection: ops/lib/loop_rehearsal.ex -- `own_paths/1` keeps every path of the `HEAD` diff during a merge; oracle mutant: it rejects every path of `HEAD...MERGE_HEAD` instead
  Caught-by: ops/test/loop_rehearsal_merge_test.exs -- coding-loop/FR-669/S1 names `rehearse m` under the first; coding-loop/FR-669/S2 names only `rehearse c` under the oracle mutant

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate judge-a-merge-by-the-lanes-own-changes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verify: `mix precommit` green on tree 3808f0c78e7f; `openspec validate judge-a-merge-by-the-lanes-own-changes --strict` valid; `GATEHOUSE_BASE=server/main MIX_ENV=test mix gatehouse.openspec.check` exits 0 after the approval.
