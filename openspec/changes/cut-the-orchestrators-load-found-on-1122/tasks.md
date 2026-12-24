## 1. Asks the runner settles (target: orchestrator asks 10 a day, from 42; open asks 30, from 146)

- [ ] 1.1 Write `coding-loop/FR-1498/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/load_red_rerun_test.exs`, using a fixture failure report (one ExUnit timeout, 24 skipped, load 200 on 16 cores) and a stubbed load reader. S1 and S3 are red on the base, which stalls with `the turn moved no line`. Then add the load-red read to the runner's stall path (design D1). Verify S1 to S3. Oracle: a runner that reruns every red at high load fails S2; one that reruns twice fails S3. {tier: standard}

## 2. Loop commands without a build (target: p90 5 s per served command, from about 12 min under load)

- [ ] 2.1 Write `coding-loop/FR-1499/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/served_commands_test.exs`, with a watch started on a temporary state directory and a process that holds the build lock. S1 is red on the base, which has no socket. Then add the listener and the client script (design D2). Verify S1 and S2. Oracle: a client that boots Mix waits on the held lock in S1. {tier: standard}
- [ ] 2.2 After 2.1, write `coding-loop/FR-1500/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/remote_client_test.exs`, with a fixture hosts file, `ssh` stubbed to a local shell, and a unit environment that sets `GATEHOUSE_ACTOR=runner`. Both are red on the base. Then add identity, rev read and retry, and the root check (design D3). Verify S1 and S2. Oracle: a client that passes the unit's actor through is refused in S1.
- [ ] 2.3 Write `coding-loop/FR-1501/S1` to `S3` first in `packages/lagrange_loop/test/mix/tasks/lagrange_loop_flags_test.exs`. S1 and S2 are red on the base, which refuses `--reason` and takes no inbox switch. Then widen `@takes` (design D4). Verify S1 to S3. {tier: standard}
- [ ] 2.4 After 2.2, name the client in the orchestrator skill and drop the `/tmp` wrapper step from it. Verify `mix gatehouse.openspec.check` passes its prompt-names check. {no-behavior: text only} {tier: standard}

## 3. Heavy work through admission (target: 0 duplicate heavy runs in one tree, from 2; 0 agent heavy runs outside the queue)

- [ ] 3.1 Write `testing/FR-1490/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_run_join_test.exs` and the hook case in `packages/gatehouse/test/gatehouse/hooks/heavy_route_test.exs`, with a stub heavy command that sleeps on a state file. S1 and S2 are red on the base, which starts a second run. Then key runs by tree and argv and route matching agent commands (design D5). Verify S1 to S3. Oracle: a key without the tree joins runs of different trees. {tier: standard}

## 4. Check host refresh (target: 0 stale lane-gate landings, from 44 stale rows in 3 days; check-host share is measured by `count-a-hosts-effective-cores-in-its-load-rules`)

- [ ] 4.1 Write `deployment/FR-549/S1` and `S2` first in `packages/lagrange_host/test/lane_gate_refresh_test.exs`, with a fixture mirror, a seat clone and a stubbed heavy queue. S1 is red on the base, which proves the head as sent. Then add the admission merge to `lagrange-lane-gate` (design D6). Verify S1 and S2. {tier: standard}

## 5. Batching (target: 0.5 or fewer prepush runs per landed lane, from 1.0)

- [ ] 5.1 Write `coding-loop/FR-760/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_batch_test.exs`, with three fixture branches and a stubbed `mix lagrange.land`. S1 is red on the base, which starts three prepush runs. Then call the batch command from the watch tick (design D7). Verify S1 and S2. {tier: standard}

## 6. No silent failures (target: 0 branches reported pushed and absent, from 2; 0 approve commits under an `error:` line, from 1)

- [ ] 6.1 Write `coding-loop/FR-761/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_remote_test.exs`, with a bare remote and a refusing pre-push hook. S1 is red on the base. Then add the remote read-back (design D8). Verify S1 and S2. {tier: standard}
- [ ] 6.2 Write `testing/FR-1489/S1` and `S2` first in `packages/gatehouse/test/gatehouse/hooks/pre_push_deps_test.exs`, with a temporary repository, a second worktree and a fixture `deps/`. S1 is red on the base. Then add the resolution (design D9). Verify S1 and S2. {tier: standard}
- [ ] 6.3 Write `verification/FR-1394/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_labels_test.exs`. S1 is red on the base, which prints `error:`. Then relabel (design D10). Verify S1 and S2. {tier: standard}

## 7. Delegation (target: about 1 core for 4 delegated agents' setup, from about 6; 0 fresh clones per agent)

- [ ] 7.1 After 2.1, write `deployment/FR-547/S1` and `S2` first in `packages/lagrange_host/test/loop_host_delegates_test.exs` over the generated role vars and a served socket with a fixture group. Both are red on the base. Then add the delegate rows, the group and the converge check. Verify S1 and S2. {tier: standard}
- [ ] 7.2 Write `deployment/FR-548/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs`, with a fixture warm clone. S1 is red on the base, which clones. Then add the warm-clone path to `mix gatehouse.lane.new` and the role's refresh. Verify S1 and S2. {tier: standard}

## 8. Person steps (target: 15 person rows a day, from 44; 1 terminal step per lane)

- [ ] 8.1 After `run-person-steps-from-a-runbook` 1.1, write `coding-loop/FR-762/S1` to `S3` first in `packages/gatehouse/test/gatehouse/person_lane_test.exs`, with a temporary repository, two prepared steps and a scripted yes or no. All are red on the base. Then add `--lane` (design D11). Verify S1 to S3. Oracle: a command that applies before the question fails S3. {tier: standard}

## 9. No chatter (target: 0 notifications after a hand-back, from 10)

- [ ] 9.1 Write `coding-loop/FR-763/S1` first in `packages/lagrange_loop/test/lagrange/loop/hand_back_waiters_test.exs` over a hand-back record built with two open waiters. It is red on the base, which has no `left_running` field. Then add the field and the skill rule (design D12). Verify S1. {tier: standard}

## 10. Gates

- [ ] 10.1 Run `openspec validate cut-the-orchestrators-load-found-on-1122 --strict`, `mix gatehouse.openspec.check` and `mix precommit`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 10.2 Two weeks after the last group lands, recount the Metric table from `decisions.tsv` and the loop's `metrics`, and record each as `MEASURED <date>` in `docs/agents/measurements.md`. Verify each target is met or opens a draft naming the gap. {no-behavior: measurement} {tier: standard}
