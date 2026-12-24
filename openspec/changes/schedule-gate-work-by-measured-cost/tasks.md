## 1. A verdict is a fact about a tree (`testing/FR-1217`)

- [x] 1.1 Write `testing/FR-1217/S1`, `S2` and `S3` first in `packages/gatehouse/test/gatehouse/tree_verdict_test.exs` over a fixture repository; red while `passed?/3` matches the commit. Then make `Gatehouse.Gates.passed?/3` resolve the commit's tree and accept a ledger row or a verdict record row of that tree, keep the commit match only for a two-column row, and make `record_commit/3` (so `mix gatehouse.passed.record`) also write the `prepush` verdict record row (design D1). Verify S1 to S3, `gates_tree_pass_test.exs` and `pass_import_test.exs`. Fault-injection: match the commit again in `passed?/3`; S1 fails. Caught-by: `tree_verdict_test.exs`. {tokens: 40000}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the original commit-only lookup failed all three new tests, including a reworded commit and an inconsistent tree column.
  Caught-by: packages/gatehouse/test/gatehouse/tree_verdict_test.exs -- testing/FR-1217/S1 to S3.
- [x] 1.2 Write `testing/FR-1217/S4` first in `packages/gatehouse/test/gatehouse/tree_verdict_test.exs` (gate side) and `packages/lagrange_host/test/loop_host_green_proof_test.exs` (exit 130 and 137); red while a killed run writes `failed`. Then write no verdict for an `environment`, timed-out, signalled or cancelled run in `Gatehouse.Gates`, and make `lagrange-green` mark a sha `failed` only on exit 1 (design D2). Verify S4 and the existing green-proof tests. Fault-injection: treat exit 137 as red in `lagrange-green`; S4 fails. Caught-by: `loop_host_green_proof_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green -- treating a signalled process as a failed test leaves a failed marker.
  Caught-by: packages/lagrange_host/test/loop_host_green_deadline_test.exs -- testing/FR-1217/S4 checks exits 75, 130, 137 and 143 before a real failure.

## 2. One prepush per tree across hosts (`testing/FR-1218`)

- [ ] 2.1 Write `testing/FR-1218/S1` and `S4` first in `packages/gatehouse/test/gatehouse/pass_share_test.exs` with a scripted ssh runner; red with no tree import and no export. Then match `Gatehouse.PassImport` rows by tree, add `mix gatehouse.passed.export` and `mix gatehouse.passed.accept`, read `passes: [host:]` from `.gatehouse.exs`, and make `priv/githooks/pre-push` import before refusing and export after accepting (design D3). Verify S1, S4 and `pass_import_test.exs`. Fault-injection: block the push when the export fails; S4 fails. Caught-by: `pass_share_test.exs`. {tokens: 60000} {tier: standard}
- [ ] 2.2 Write `testing/FR-1218/S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`; red while `lagrange-prepush` starts a unit for a passed tree. Then link each seat's and the watch checkout's `.git/gatehouse` to one directory per product in the `loop_host` role, and make `lagrange-prepush` look up the tree and exit 0 printing the verdict (design D3). Verify S3, the existing prepush tests, and a second converge that changes nothing. Fault-injection: look up by sha instead of tree; S3 fails. Caught-by: `loop_host_prepush_test.exs`. {tokens: 45000} {tier: standard}
- [ ] 2.3 Write `testing/FR-1218/S2` first in `packages/lagrange_loop/test/lagrange/loop/staging_shared_pass_test.exs` over a fixture shared record; red while the staging step's root has its own record. Then point `Lagrange.Loop.Staging` at the shared record the role links (design D3). Verify S2 and `staging_test.exs`. Fault-injection: read the watch checkout's own record; S2 fails. Caught-by: `staging_shared_pass_test.exs`. {tokens: 25000} {tier: standard}
- [ ] 2.4 {no-behavior: measurement} After 1.1 to 2.3 reach the loop host and RESHER names its pass host, count full `prepush` runs per distinct tree landed on RESHER `main` over one day; oracle: at most 1, against 3 for tree `ace632992eb5` on 2026-11-12; `MEASURED <date>` in `docs/measurements/2026.md`. {tokens: 10000} {tier: standard}

## 3. Order by failure rate (`testing/FR-1219`)

- [x] 3.1 Write `testing/FR-1219/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_order_test.exs` over fixture `gate_step` events; red while ready steps start in list order. Then order the steps that wait for a slot in `Gatehouse.Gates` by design D4, counting only graded runs. Verify S1 to S3 and `gates_beside_test.exs`. Fault-injection: order by duration alone; S1 fails. Caught-by: `gates_order_test.exs`. {tokens: 50000}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the original list order started the slow step first.
  Caught-by: packages/gatehouse/test/gatehouse/gates_order_test.exs -- testing/FR-1219/S1.
- [ ] 3.2 {no-behavior: measurement} Replay the last 50 graded runs of `mix prepush` in list order and in the new order on the loop host; oracle: the mean time to the first failure falls; `MEASURED <date>`. {tokens: 15000} {tier: standard}

## 4. One pack (`testing/FR-1220`)

- [ ] 4.1 Write `testing/FR-1220/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/pack_test.exs`; red while each lane directory is packed on its own. Then pack the run's files together over the host's test slots and split a file by the per-test times in `Gatehouse.Tests.Affected` and `Gatehouse.Tests.Lanes` (design D5). Verify S1 to S3 and `affected_test.exs`. Fault-injection: split a file that has `setup_all`; S3 fails. Caught-by: `pack_test.exs`. {tokens: 80000} {tier: standard}
- [ ] 4.2 {no-behavior: measurement} Compare the longest worker's actual time before and after on a full `mix prepush`; oracle: the gap between the longest and the mean worker falls; `MEASURED <date>`. {tokens: 15000} {tier: standard}

## 5. Batched landing (`testing/FR-1221`)

- [ ] 5.1 Write `testing/FR-1221/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/land_batch_test.exs` over a fixture repository and a scripted prepush; red while each head is graded alone. Then add the batch, the merge-tree lookup, the bisect and the batch size to `Lagrange.Loop.Land` and its queue (design D6). Verify S1 to S4 and `runner_land_push_test.exs`. Fault-injection: land the whole batch when the first half is red; S2 fails. Caught-by: `land_batch_test.exs`. {tokens: 100000} {tier: standard}
- [ ] 5.2 {no-behavior: measurement} Land twelve heads from a backlog with and without batching on the loop host; oracle: prepush runs per landed head fall; `MEASURED <date>`. {tokens: 15000} {tier: standard}

## 6. Platform tests once per platform version (`testing/FR-1222`)

- [x] 6.1 {no-behavior: a reading; its result edits design.md} Read what `test/hooks/hooks_test.sh`, `approve_flow_test.sh`, `write_gaps_test.sh` and `skill_budget_test.sh` assert in a RESHER checkout and record in design D7 which assert platform behaviour; a person or RESHER's lane does this, since this repository's lane may not read it. Verify D7 names each script with a verdict. {tokens: 10000}
  Verified: D7 classifies all four scripts against the consumer checkout.
- [ ] 6.2 Write `testing/FR-1222/S1` to `S4` first in `packages/gatehouse/test/gatehouse/platform_row_test.exs`; red with no row reader. Then add the platform row, written by the platform's gates, and `mix gatehouse.platform.check` (design D7). Verify S1 to S4. Fault-injection: read the latest row whatever the pin; S3 fails. Caught-by: `platform_row_test.exs`. {tokens: 60000} {tier: standard}
- [ ] 6.3 Port the qualifying shell tests of 6.1 into the platform's suite. Verify the platform's gates run them and write the row. {tokens: 40000}

## 7. Gates

- [ ] 7.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate schedule-gate-work-by-measured-cost --strict`. Verify each exits 0. {tokens: 20000} {tier: standard}
