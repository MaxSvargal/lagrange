## 1. Snapshot and restore

- [x] 1.1 Write `platform/FR-349/S1` and `S3` first in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_restore_test.exs` over a fixture product and framework built as `lagrange_upgrade_test.exs` builds them; S1 is red today, which leaves `site.yml` rewritten. Then add the snapshot of design D1 and the restore of design D2 to `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`, in place of `restore/6`, called after `finish/4` as well. Verify the file and `lagrange_upgrade_test.exs` pass. {tokens: 40000}
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- restore only after a failed upgrader, as today: S1 fails because `site.yml` stays rewritten
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_restore_test.exs -- S1 fails on the status after a red precommit
  Oracle: a restore through `git checkout -- .` alone passes S1's tracked files and fails S1's untracked file and S2.
- [x] 1.2 Write `platform/FR-349/S2` first in the same file; red after 1.1 if added files are not removed. Then remove the added paths and print the restored paths and the ref. Verify the file passes. {after: 1.1} {tokens: 20000}
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- skip the added paths: S2 fails because `lib/new.ex` stays
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_restore_test.exs -- S2 fails on `lib/new.ex` still present
  Oracle: a restore that deletes every untracked file passes S2 and fails S1's untracked file.

## 2. Docs and gates

- [x] 2.1 Update the task's `@moduledoc` and `packages/lagrange_gen/usage-rules.md` where they say what a failed upgrade puts back. Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: documentation and gate runs} {tokens: 5000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
