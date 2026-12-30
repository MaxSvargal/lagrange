## 1. No room is no red (`landing/FR-014`)

- [x] 1.1 Write `landing/FR-014/S1` and `S2` in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` and `S3` in `packages/gatehouse/test/gatehouse/landing_test.exs`, then answer `{:lost, output}` from `MergeDrivers.regenerate/3`, `MergeDrivers.ash_sections/2`, `Landing.checks/2` and `Landing.guards/4` by `Gatehouse.StaticCheck.lost?/1`, and end `Gatehouse.HotfixLand` with 75 on it (design D1). Fault-injection plan: read a lost step as a red; S1 and S2 fail. Keep a lost base; S3 fails. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/hotfix_land_batch_test.exs test/gatehouse/landing_test.exs test/gatehouse/hotfix_land_test.exs test/gatehouse/merge_drivers_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:586 -- a step without a verdict read as a red
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs:277 -- FR-014/S1 went red, S2 at :307 and S3 in landing_test.exs:50 on their own faults

## 2. The landing apart from the pass (`coding-loop/FR-12474`)

- [x] 2.1 Write `coding-loop/FR-12474/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs` and `S4`, `S5` in `steward_repo_flag_test.exs`, then add `--land` and `--no-land` to `mix lagrange.loop steward`, `Steward.land/2`, `land:` of `HandbackLand.check/3`, and the lock of the landing's worktree (design D2, D3, D4). Fault-injection plan: ignore `land:`; S1 and S4 fail. Write the outcome without reading the report again; S2 fails. Leave the lock out; S3 fails. Leave the hold out; S5 fails. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs test/lagrange/loop/steward_repo_flag_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:101 -- `land:` ignored
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:497 -- FR-12474/S1 went red; S2 at :514, S3 at :530, S4 and S5 in steward_repo_flag_test.exs on their own faults
- [x] 2.2 Write `coding-loop/FR-12474/S6` in `packages/lagrange_host/test/loop_host_steward_test.exs` and `S7` in `steward_prebuilt_test.exs`, then add the pair `lagrange-landing@.service` and `.timer` to the `loop_host` role, one timer for each repository of the policy, `--no-land` to the unit of the pass, and the landing's unit to the proxy of the steward in the `egress_proxy` role (design D5). Existing tests that change with it: the list of units in `steward_prebuilt_test.exs`, the list of the role's files in `loop_host_steward_test.exs`, the wait of the unattended units in `loop_host_mix_test.exs`, and the drop-ins of `deployment/FR-2211/S1` in `egress_proxy_role_test.exs`. Fault-injection plan: leave `--no-land` out; S6 fails. Leave `unique` out; S7 fails. {after: 2.1} {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_steward_test.exs test/steward_prebuilt_test.exs test/loop_host_mix_test.exs test/egress_proxy_role_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2 -- the pass without `--no-land`
  Caught-by: packages/lagrange_host/test/loop_host_steward_test.exs:125 -- FR-12474/S6 went red; S7 in steward_prebuilt_test.exs:135 on its own fault

## 3. The command that starts a lane (`coding-loop/FR-12475`)

- [x] 3.1 Write `coding-loop/FR-12475/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs` with a stub program and `S3` in `packages/lagrange_host/test/loop_host_profile_render_test.exs`, then add `lane_launch` to `Lagrange.Loop.HostProfile` and the profile's template, run it where a lane has no `NAME.launch`, and correct `lanes.md` and `tools.md` of the orchestrator's skill (design D6). Fault-injection plan: leave the name out of the command; S1 fails. Take any end of the program as a start; S2 fails. Leave the line of the template out; S3 fails. {after: 2.1} {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs test/lagrange/loop/host_profile_test.exs` is green, and `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_profile_render_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:684 -- the lane name left out of the command
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:592 -- FR-12475/S1 went red; S2 at :600, S3 in loop_host_profile_render_test.exs:83

## 4. A red after a wait (`coding-loop/FR-12476`)

- [x] 4.1 Write `coding-loop/FR-12476/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then read a lane's own `RED` lines before the words of a busy host in `HandbackLand`. Fault-injection plan: read the busy host first; S1 fails. Refuse on every `RED`; S2 fails. {after: 2.1} {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:521 -- the busy host read before a red
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:556 -- FR-12476/S1 went red; S2 at :569
