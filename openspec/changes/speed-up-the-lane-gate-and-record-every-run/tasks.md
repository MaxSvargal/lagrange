## 1. The lane gate (`deployment/FR-9335` to `deployment/FR-9338`)

- [ ] 1.1 Write `deployment/FR-9335/S1`, `deployment/FR-9336/S1`, `S2`, `deployment/FR-9337/S1` and `deployment/FR-9338/S1` in `packages/lagrange_host/test/loop_host_lane_gate_cost_test.exs`, then the `stats` verb, the row's `wait_s` and `oom`, `fail_fast`, `memory_floor`, `unit_loaded` and `stop_unit` in `lagrange-lane-gate`. Built on lane `lgcheckspeed-1213`. {tier: standard}
  Verify: `bash -n` and `shellcheck -S warning` on the script; the `:local_play` tier is held back on 178, so each scenario was run against the script in a scratch world of stub `systemd-run`, `systemctl`, `mix` and `lagrange-as` (2026-12-13): stats printed the two lines of S1; a lane run got `GATEHOUSE_KEEP_GOING=0 FIRST_RED=1`, `--keep-going` got `GATEHOUSE_KEEP_GOING=1`; admission waited at 4000 MB and at 12000 MB with full swap and admitted at 30000 MB; a dead holder's listed unit was stopped once, a collected one not at all.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `stop_unit` without its `unit_loaded` test; the collected unit was stopped (1 stop) in the scratch run of S1.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `host_busy` without `memory_floor`; admission admitted at 12000 MB with 257 pages swapped in a second.
- [x] 1.2 Write `deployment/FR-9394/S1` in `packages/lagrange_host/test/loop_host_gate_before_setup_test.exs`, then move the loop owner's checkouts and setup after the gate scripts in `checkouts.yml`. On 2026-12-25 a converge of 178 waited over an hour in the setup for a seat the old admission rule refused. {tier: mechanical}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml -- the setup back before the gate entry
  Caught-by: packages/lagrange_host/test/loop_host_gate_before_setup_test.exs -- "every gate script is written before the loop owner's setup"

## 2. The gate's steps (`testing/FR-9173`, `testing/FR-9174`)

- [x] 2.1 Write `testing/FR-9173/S1`, `S2`, `testing/FR-9174/S1`, `S2` in `packages/gatehouse/test/gatehouse/gates_silent_step_test.exs`, then `silent/2` in `Gatehouse.Gates`, `GATEHOUSE_STEP_SILENT_S` and `GATEHOUSE_PRECOMMIT_FIRST_RED` in `Gatehouse.Config` and the precommit stage in `Gatehouse.Gates.Cheap`. {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/gates_silent_step_test.exs`: 4 passed (2026-12-13).
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/cheap.ex -- GATEHOUSE_PRECOMMIT_FIRST_RED=1 puts no precommit step in the cheap stage
  Caught-by: packages/gatehouse/test/gatehouse/gates_silent_step_test.exs -- "a precommit's first red starts no later step under GATEHOUSE_PRECOMMIT_FIRST_RED=1"

## 3. The loop (`coding-loop/FR-10146` to `coding-loop/FR-10148`)

- [ ] 3.1 Write `coding-loop/FR-10146/S1`, `S2` in `packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs` and `coding-loop/FR-10147/S1`, `S2` in `packages/lagrange_loop/test/lagrange/loop/memory_hold_test.exs`, then `removed_on_base?/2` in `Lagrange.Loop.Runner`, `removed/3` in `Lagrange.Loop.BaseChanged`, `memory_hold/1` and `under_memory/3` in `Lagrange.Loop.Limits` and the held limit in `Lagrange.Loop.Watch`. {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/memory_hold_test.exs,packages/lagrange_loop/test/lagrange/loop/base_changed_answer_test.exs`: 13 passed (2026-12-13).
- [x] 3.2 Write `coding-loop/FR-10148/S1` in `packages/gatehouse_openspec/test/claude_plugin/lane_protocol_test.exs`, then the waiter rule in the `lagrange-lane-protocol` skill. {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin/lane_protocol_test.exs`: 2 passed (2026-12-13).
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md -- the waiter rule removed from the skill
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_protocol_test.exs -- "coding-loop/FR-10148/S1 a waiter's pause blocks on an empty pipe, never on /dev/zero"

## 4. Gates and measurement

- [ ] 4.1 Run `mix openspec.check` and one `lagrange-lane-run lagrange precommit --wait 7000`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
- [ ] 4.2 {needs: host 178} Two days after 178 converges the role with 1.1, record MEASURED in design.md `lagrange-lane-gate lagrange stats --since` and `resher stats` against the Why's numbers, and the OOM kills per day from the user journal. {after: 4.1} {no-behavior: a measurement} {tier: mechanical}
