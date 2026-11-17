## 1. A baseline finding at the base is a note (`testing/FR-1249`)

- [x] 1.1 Write `testing/FR-1249/S1` to `S3` first in
  `packages/gatehouse/test/gatehouse/package_surface_base_test.exs` over a
  two-commit fixture repository; red on `main`, where S1 and the base half
  of S3 fail. Then compare each baseline step's findings with the base's
  from the cached facts, by design D4, in `Gatehouse.Bookkeeping` so every
  baseline step shares it. Verify: the file passes, and the
  `testing/FR-303` tests still pass unchanged. Oracle: a lane finding is
  one whose key is absent at the base; a check that compared counts
  instead of keys passes S3 wrongly.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/package_surface_base_test.exs test/gatehouse/stale_rows_test.exs test/gatehouse/package_surface_test.exs test/gatehouse/package_surface` (S1 and the base half of S3 red before the change). The base pass reads no compiled package, so a call only this build's compiler sees counts for the lane.
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/at_base.ex -- `split/2` kept every finding the lane's, whatever the base held
  Caught-by: packages/gatehouse/test/gatehouse/package_surface_base_test.exs:72 -- "a stale row the base already had is a note, and the step passes" (and :106)

## 2. The rehearsal step judges a lane's own changes (`coding-loop/FR-390`)

- [x] 2.1 Write `coding-loop/FR-390/S1` to `S3` first in
  `ops/test/loop_rehearsal_own_changes_test.exs`; red on `main`, where
  `prepush` fails S1 on the 12 other changes. Then apply the touched scope
  in every gate and print other changes as one base note, by design D3
  and D5. Verify: the file passes, and `loop_rehearsal_scope_test.exs`
  still passes. Oracle: S2 fails when the step drops the lane's own
  change with the others.
  Verify: `mix test ops/test/loop_rehearsal_own_changes_test.exs ops/test/loop_rehearsal_scope_test.exs ops/test/gates/loop_rehearsal_test.exs ops/test/land_test.exs` (all three new tests red before the change). A stale own record that did not converge names its last outcome.
  Fault-injection: ops/lib/loop_rehearsal.ex -- at scope `all` the lane's own changes were judged with the others, as notes
  Caught-by: ops/test/loop_rehearsal_own_changes_test.exs:91 -- "the lane's own stale record still fails, naming it and not the others"

## 3. The host prepush derives the records (`coding-loop/FR-389`)

- [x] 3.1 Write `coding-loop/FR-389/S3` first in
  `packages/gatehouse/test/gatehouse/pass_import_records_test.exs`, then
  add `--patch` to `mix gatehouse.passed.import`: apply on SHA, refuse a
  path outside design D2, commit alone with `Records-For:`, import for
  the new commit. Verify: the file passes, and `pass_import_tree_test.exs`
  still passes. Oracle: S3 fails when the path check runs after the
  commit.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/pass_import_records_test.exs test/gatehouse/pass_import_tree_test.exs test/gatehouse/pass_import_test.exs` (S3 and the commit test red before the change). The patch is applied in a scratch index first, so the remote row is checked against the patched tree before anything is written.
  Fault-injection: packages/gatehouse/lib/gatehouse/pass_import.ex -- the path check ran after the records commit
  Caught-by: packages/gatehouse/test/gatehouse/pass_import_records_test.exs:95 -- "a patch outside the records is refused naming the path, with nothing committed"
- [x] 3.2 Write `coding-loop/FR-389/S1` and `S2` first in
  `packages/lagrange_host/test/loop_host_prepush_derive_test.exs` with a
  stub agent CLI and a stub `mix`, then add the derive phase and
  `PREPUSH_DERIVE` to `lagrange-prepush` and the records patch beside the
  exit file, by design D1. Verify: the file passes, and
  `loop_host_prepush_test.exs` still passes. Oracle: S1 fails when the
  phase rehearses per change instead of in one turn (two CLI calls).
  Verify: `cd packages/lagrange_host && mix test test/loop_host_prepush_derive_test.exs && mix test test/loop_host_prepush_test.exs --include local_play`, and `cd packages/gatehouse && mix test test/gatehouse/package_surface_drop_stale_test.exs` (S1 and S2 red before the change). The baseline drop is the new `mix gatehouse.surface --drop-stale`, which writes no finding into the baseline as `--write` would. The gate wrapper records no pass for a checkout not clean at SHA, so the unit records SHA under the derived tree itself after a green run; the checkout is forced so a derived record does not carry to the next run.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- the derive phase rehearsed each change in its own turn
  Caught-by: packages/lagrange_host/test/loop_host_prepush_derive_test.exs:144 -- "the stale records are rehearsed in one turn and travel with the pass"
- [x] 3.3 Make `mix gatehouse.handback` and `mix lagrange.land` import the
  host pass with its patch. Verify: `gatehouse_handback_test.exs` and
  `land_test.exs` pass with a fixture host pass carrying a patch, and the
  landed branch holds the records commit. Oracle: the land test fails
  when the patch is applied on the merged tip instead of on SHA.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/handback_test.exs test/gatehouse/pass_import_records_test.exs test/gatehouse/pass_import_tree_test.exs test/gatehouse/pass_import_test.exs`, and `mix test ops/test/land_test.exs` (unchanged). The hand-back reads the log path from the `lagrange-prepush --wait` output and fetches `<stem>.records.patch` beside it; the lane branch holds the records commit before it lands. Land side by design D6 (owner pick): the landing imports no patch, so there is no land code and no land test for it. The shipped commit hooks accept the records commit, which has no `Change:` trailer.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/host.ex -- the hand-back imported the host pass without the records patch
  Caught-by: packages/gatehouse/test/gatehouse/handback_test.exs:206 -- "a host pass with a records patch lands on the lane as one records commit"
  Fault-injection: packages/gatehouse/priv/githooks/commit-msg -- the hook refused a message with no `Change:` trailer
  Caught-by: packages/gatehouse/test/gatehouse/pass_import_records_test.exs:94 -- "the shipped commit hooks accept the records commit, which has no Change: trailer"

- [ ] 3.4 Key the rehearsal record on the accounting files of
  `coding-loop/FR-246` (`runner.ex`, `prompt.ex`, `status.ex`, `agent/`)
  instead of the whole `packages/lagrange_loop/lib` tree (SCR-002): write
  `coding-loop/FR-246/S8` first in the `loop.rehearsal` step test, red on
  the whole-lib key, then change `tree/1` in `ops/lib/loop_rehearsal.ex`
  and `Lagrange.Loop.Rehearsal`, and read a whole-lib record as stale once.
  Done when S2, S4 and S8 pass and the `--stale` set of `coding-loop/FR-351`
  skips a record after a lib change outside the accounting files.

## 4. Close

- [x] 4.1 Run `mix precommit`, `openspec validate
  derive-gate-records-on-the-proven-tree --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when
  all are green.
  {no-behavior: a gate run}
  Verify: `mix precommit` green, `openspec validate derive-gate-records-on-the-proven-tree --strict` valid, `mix gatehouse.openspec.ids` 0 collisions. `mix gatehouse.openspec.check` fails only on files this change does not touch, base findings fixed elsewhere: SpecBytes on `openspec/specs/testing/spec.md`, SpecRefs on `openspec/specs/verification/spec.md:1038`, PersonFiles on `prepare-a-products-browser-tier-on-a-loop-host`, ScrStatus on `fail-a-gate-in-seconds-on-a-missing-input` and `stabilize-the-loop-and-main-gate`.
- [ ] 4.2 After landing, count the next 50 host prepushes from
  `~/loops/logs/prepush-*.exit` and `.log`: reds whose only failed step is
  `loop.rehearsal` or a baseline step on rows outside the diff, and the
  green share. Record them as MEASURED in `docs/agents/measurements.md`.
  Done when the figures are recorded against the Metric targets.
  {no-behavior: a measurement}
