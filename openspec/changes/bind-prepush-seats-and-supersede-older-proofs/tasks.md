## 1. The seat count and supersede

- [ ] 1.1 Write `deployment/FR-317/S1` to `S3`, `deployment/FR-318/S1` to `S3` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red on the base `lagrange-prepush`. Then add the start lock, the unit count and the supersede step by design D1 and D2. Verify the file. Fault-injection: drop the lock / Caught-by: `deployment/FR-317/S2`. Fault-injection: drop the active count / Caught-by: `deployment/FR-317/S1`. Fault-injection: skip the `main` guard / Caught-by: `deployment/FR-318/S2`.

## 2. The background gate

- [ ] 2.1 Write `testing/FR-1207/S1` first in `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs`, red on the base `gate-worker.sh`. Then write the log and remove the shadow build after a failure by design D3. Verify the file. Fault-injection: keep the shadow `_build` after a failure / Caught-by: `testing/FR-1207/S1`.

## 3. A light slot

- [ ] 3.1 Write `testing/FR-1208/S1` first in `packages/gatehouse/test/gatehouse/gate_slot_test.exs`, red on the base `gate_slot.exs`. Then add `light: true` and wrap `openspec.check` with it in the root `mix.exs`; `ops/test/gate_slot_aliases_test.exs` expects it. Verify both files. Fault-injection: give a light command the gate pool's ports / Caught-by: `testing/FR-1208/S1`.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
