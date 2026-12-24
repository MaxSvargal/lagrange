## 1. The hotfix check (`deployment/FR-1683`)

- [ ] 1.1 Write `deployment/FR-1683/S1` to `S6` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` over the existing sandbox (`TRAINQ_SIM`, a bare repository and its base clone) with a stub gate script that answers from a sequence file and records its calls, and `TRAINQ_HOTFIX_RETRY_S=1`, `TRAINQ_HOTFIX_WAIT_S=1`; S1 to S4 are red on the base, where the verb lands with no check. Then carry `hotfix_gate`, `hotfix_merge`, `hotfix_land`, the new `do_hotfix` and `hotfix_prove` of the host copy (design.md, Context) into `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` (design D1, D2, D3, D6, D7), and update `deployment/FR-1624/S3`'s assertion on the dry-run plan. {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- push main before the check; S2 finds main moved after a red check.
  Caught-by: `deployment/FR-1683/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- treat exit 255 as a red; S3 finds no `HOTFIX h3` line and one check call.
  Caught-by: `deployment/FR-1683/S3`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- accept a green on a main that moved; S4 finds one `HOTFIX-CHECK h4` line.
  Caught-by: `deployment/FR-1683/S4`.

## 2. The main red alert (`deployment/FR-1684`)

- [ ] 2.1 Write `deployment/FR-1684/S1` and `S2` first in `packages/lagrange_host/test/loop_host_trainq_test.exs`; S2 calls `red_class` through the script's functions with a fixture flight base. Then add `main_red` and its calls in `hotfix_prove`, `hotfix_land` and `red_class` (design D5). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- key `main-red.tsv` by test only; S2 finds one line instead of two.
  Caught-by: `deployment/FR-1684/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- drop the row check; S1 finds two lines.
  Caught-by: `deployment/FR-1684/S1`.

## 3. The precommit before the selected tests (`deployment/FR-1932`)

- [ ] 3.1 Write `deployment/FR-1932/S1` and `S2` first in `packages/lagrange_host/test/loop_host_trainq_hotfix_precommit_test.exs`, with the sandbox repository and the stub gate of `loop_host_trainq_test.exs`, the stub recording each call's arguments and answering by gate name; S1 is red after task 1.1 (its first call is `step:affected`). Then make the hotfix check call `hotfix_gate` with `precommit` first, go on only on exit 0, run it again on each recheck (design D9, D11), log its red with `red_steps` (D10), and update the call lists of `deployment/FR-1683/S1` and `S4`. {after: 1.1} {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_hotfix_precommit_test.exs test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- start `step:affected` whatever the precommit answered; S1 records two calls.
  Caught-by: `deployment/FR-1932/S1`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- skip the precommit after a 75; S2 counts one `precommit` call.
  Caught-by: `deployment/FR-1932/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- run the precommit only on the first check, not on a recheck; S4 counts one `precommit` call.
  Caught-by: `deployment/FR-1683/S4`.
- [ ] 3.2 {no-behavior: measurement} MEASURE on the check host three `lagrange-lane-gate lagrange precommit --wait --commit=SHA` runs of a one-package diff (read only, no other load added) and record the seconds as `MEASURED <date>` in `docs/agents/measurements.md`, beside the `step:affected` seconds of the same trees from their logs. Verify: the row exists and names both figures. {tokens: 8000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate gate-a-hotfix-on-its-precommit-and-alert-a-red-main --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
