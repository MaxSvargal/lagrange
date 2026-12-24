## 1. The tracked script and its unit (`deployment/FR-1624`)

- [ ] 1.1 Write `deployment/FR-1624/S2` to `S4` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` over a sandbox (`TRAINQ_SIM`, a bare repository and its base clone, `TRAINQ_GATE_SSH=echo gate`); all are red on the base, where no tracked script exists. Then copy `/home/dev2/orch/trainq.sh` unchanged to `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` with one shellcheck directive line (design D2). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178); `diff` of the input copy and the tracked file shows only line 2, that comment, the two kills and the app-root checks (`top_app`, `test_path`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- drop the `resher: ` prefix of `ev`; S2 finds the RESHER QUEUED line without it.
  Caught-by: `deployment/FR-1624/S2`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq` -- push main in the dry run; S3 finds the bare repository's main moved.
  Caught-by: `deployment/FR-1624/S3`.
- [ ] 1.2 Write `deployment/FR-1624/S1` first (`:local_play`), then add `tasks/trainq.yml`, `templates/lagrange-trainq.service.j2`, `templates/lagrange-trainq.timer.j2`, the `lagrange_trainq_*` defaults and the include in `tasks/main.yml` (design D3, D4). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs --include local_play` green on a host with the local play.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-trainq.service.j2` -- leave out `KillMode=process`; S1 finds no such line.
  Caught-by: `deployment/FR-1624/S1`.

## 2. The queue's collector (`deployment/FR-1625`)

- [ ] 2.1 Write `deployment/FR-1625/S1` first in `packages/lagrange_host/test/loop_host_trainq_test.exs` with a `systemctl` stub; then add `files/lagrange-health-trainq`, its copy in `tasks/health.yml` and its `ExecStartPre=+` line in `templates/lagrange-health.service.j2` while the queue is enabled (design D5). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-trainq` -- count only `queue/` entries; S1 finds `queued=1` instead of `queued=2`.
  Caught-by: `deployment/FR-1625/S1`.

## 3. The health row (`coding-loop/FR-1671`)

- [ ] 3.1 Write `coding-loop/FR-1671/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_trainq_test.exs` over fixture `trainq.txt` files; S1 to S3 are red on the base. Then add `packages/lagrange_loop/lib/lagrange/loop/health_pass/trainq.ex`, the call in `findings/1` and the limits `trainq_idle_minutes: 30`, `trainq_red_minutes: 60`, `trainq_red_hours: 24` in `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` (design D6). {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_trainq_test.exs` green (on 178).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/health_pass/trainq.ex` -- count the RED's own HELD-RED line as its follow-up; S3 finds no finding.
  Caught-by: `coding-loop/FR-1671/S3`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/health_pass/trainq.ex` -- match follow-ups across repositories; S3's RESHER line hides the Lagrange red.
  Caught-by: `coding-loop/FR-1671/S3`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/health_pass/trainq.ex` -- judge reds of any age; S4's 2000-minute red is found.
  Caught-by: `coding-loop/FR-1671/S4`.

## 4. Later slices (no new requirement)

- [ ] 4.1 {no-behavior: file moves under the same unit} Move the companions `lgtrain.sh`, `lgtrain-gate.sh`, `rehset.sh`, `rehset.exs`, `buildcopy.exs` and `trainq-send.sh` into the role's files and point the script at their installed paths instead of `~/orch`, each with a sandbox test of its verb (`express`, `rehsetcheck`, `seedbuild`, intake through `trainq-send.sh`). {tokens: 60000} {tier: standard}
- [ ] 4.2 {no-behavior: host cutover by the orchestrator} The orchestrator sets `lagrange_trainq_account: dev2` for 130, converges, stops the hand-run daemon and the session waiter, and checks that `systemctl status lagrange-trainq` holds `daemon2.flock` and the health pass shows no `trainq:unit`. {tokens: 5000} {tier: standard}
- [ ] 4.3 {no-behavior: removal once the platform carries the verbs} When `mix gatehouse.land bridges` prints `retire: yes` (`coding-loop/FR-1629`), remove `lagrange-trainq`, its unit, timer, collector and the health row. {tokens: 10000} {tier: standard}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate land-every-branch-through-a-platform-train-queue --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
