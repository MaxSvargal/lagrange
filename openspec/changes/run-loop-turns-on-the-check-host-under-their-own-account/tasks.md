## 1. Phase 1, the host side (target: 178 can hold agent work without touching a gate verdict)

- [ ] 1.1 Write `deployment/FR-585/S2` first in `packages/lagrange_host/test/host_fleet_derive_test.exs`; red on the base, whose rows have no `agents:`. Then let `LagrangeHost.Fleet` read and check `agents:` by design D4. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs` green. {tokens: 30000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- the `agents:` products check removed
  Caught-by: `deployment/FR-585/S2` (no error for `axonn`)
- [ ] 1.2 After 1.1, write `deployment/FR-585/S1` first in `packages/lagrange_host/test/loop_host_agents_test.exs`, a local play of a new `roles/loop_host/tasks/agents.yml` against scratch paths; red with no task file. Then add the task file, the `lagrange-agents.slice` template and the modes of design D4, option A. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_agents_test.exs --include local_play` green. {tokens: 45000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/agents.yml -- the agent account added to the owner's group
  Caught-by: `deployment/FR-585/S1` (the gate clone directory is readable by the account)
- [ ] 1.3 After 1.2, write `deployment/FR-586/S1` and `S2` first in `packages/lagrange_host/test/loop_host_agents_yield_test.exs` with a stub `/proc/loadavg` (`LAGRANGE_LANE_GATE_LOADAVG`) and a stub seat report; red on the base, which writes no yield file and has no agent admission. Then let `lagrange-lane-gate` write `/run/lagrange/agents-yield` on every busy refusal and add the admission script the agent unit runs first. Verify: the test file green. {tokens: 40000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the yield file written only for heavy refusals
  Caught-by: `deployment/FR-586/S1` (a refused light gate leaves agents admitted)

## 2. Phase 1, the loop side (target: a run's turns execute on a named host and its work reaches the loop mirror every turn)

- [ ] 2.1 Write `coding-loop/FR-838/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/remote_executor_test.exs` with a recording `ssh` script and a scratch bare mirror; red on the base, which only knows `lagrange-as`. Then add the remote prefix to `Lagrange.Loop.Agent.Cli`, the remote worktree create of design D3, and the turn-end push. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/remote_executor_test.exs` green. {tokens: 70000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the turn-end push of the keep ref skipped
  Caught-by: `coding-loop/FR-838/S1` (the mirror lacks `refs/loop/<run>/<task>`)
- [ ] 2.2 After 2.1, write `coding-loop/FR-839/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/remote_executor_link_test.exs`; red on the base. Then add cause `link`, the return to `waiting` and the leased push, and the controller watchdog in the remote unit's command. Verify: the test file green. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- `--force-with-lease` dropped from the push
  Caught-by: `coding-loop/FR-839/S2` (the stale push overwrites the ref)
- [ ] 2.3 After 2.1, write `coding-loop/FR-840/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/remote_executor_status_test.exs`; red on the base, whose rows have no `executor_host`. Then add the attribute, its migration, the status column and the per-host count in `Lagrange.Loop.Limits`. Verify: the test file green. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limits.ex -- remote turns counted against the loop host's limit
  Caught-by: `coding-loop/FR-840/S2` (the run on `h2` does not start)

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.step proposal_checks`, `mix openspec.check` and `openspec validate run-loop-turns-on-the-check-host-under-their-own-account --strict`. Verify each exits 0. {tokens: 6000} {no-behavior: gate runs; no logic}

## 4. Phase 1 on the real hosts (person)

- [ ] 4.1 {person: person/001-give-178-an-agent-account-and-sign-it-in.md} Read `df -h` and `nproc` on 178, answer open questions 1 to 5, add `agents:` to 178's fleet row, converge 178, and sign the agent account in with `claude /login` as that account. Verify: `mix host.probe --loop` on 178 shows the agent account signed in and the gate tree modes. {tokens: 3000} {no-behavior: a person step}
- [ ] 4.2 After 4.1, set `loop: [executor: "check-178"]` for the Lagrange loop for one day. Record in design.md, `## Evidence`, with `MEASURED <date>`: runs executed on 178, their turn and gate wall times against the same day's runs on 130, the lane gate's busy refusals on 178 against the 16 of 68 measured on 2026-11-24, and every `link` fault. Oracle: more busy refusals on 178 than before is a finding against the quota of design D4. {after: 4.1} {tokens: 8000} {no-behavior: a measurement; no logic}
