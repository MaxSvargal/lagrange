## 1. The hotfix check (`deployment/FR-1683`)

- [ ] 1.1 Write `deployment/FR-1683/S1` to `S6` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` over the existing sandbox (`TRAINQ_SIM`, a bare repository and its base clone) with a stub gate script that answers from a sequence file and records its calls, and `TRAINQ_HOTFIX_RETRY_S=1`, `TRAINQ_HOTFIX_WAIT_S=1`; S1 to S4 are red on the base, where the verb lands with no check. Then carry `hotfix_gate`, `hotfix_merge`, `hotfix_land`, the new `do_hotfix` and `hotfix_prove` of the host copy (design.md, Context) into `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` (design D1, D2, D3, D6, D7), and update `deployment/FR-1624/S3`'s assertion on the dry-run plan. {tokens: 45000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- push main before the check; S2 finds main moved after a red check.
  Caught-by: `deployment/FR-1683/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- treat exit 255 as a red; S3 finds no `HOTFIX h3` line and one check call.
  Caught-by: `deployment/FR-1683/S3`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- accept a green on a main that moved; S4 finds one `HOTFIX-CHECK h4` line.
  Caught-by: `deployment/FR-1683/S4`.

## 2. The main red alert (`deployment/FR-1684`)

- [ ] 2.1 Write `deployment/FR-1684/S1` and `S2` first in `packages/lagrange_host/test/loop_host_trainq_test.exs`; S2 calls `red_class` through the script's functions with a fixture flight base. Then add `main_red` and its calls in `hotfix_prove`, `hotfix_land` and `red_class` (design D5). {tokens: 25000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- key `main-red.tsv` by test only; S2 finds one line instead of two.
  Caught-by: `deployment/FR-1684/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- drop the row check; S1 finds two lines.
  Caught-by: `deployment/FR-1684/S1`.

## 3. The gate's seat for a hotfix check (`deployment/FR-1685`)

- [ ] 3.1 Write `deployment/FR-1685/S1` and `S2` first (`:local_play`) in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`; then widen the main prove condition of `deployment/FR-1678` in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` to the tip of a `hotfix/*` branch over the default branch tip (design D4), with at most the two oldest hotfix checks ahead of lane claims (design D8). {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_test.exs --include local_play` green on a host with the local play; `shellcheck -S warning` of the script reports no new finding.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` -- drop the ancestor test; S1's lane-branch call is not refused.
  Caught-by: `deployment/FR-1685/S1`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate gate-a-hotfix-on-its-precommit-and-alert-a-red-main --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
