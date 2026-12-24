## 1. The hand-off (target: a run leaves a slow server for a local lane at a boundary and loses no edit)

- [ ] 1.1 Write `coding-loop/FR-844/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/hand_to_lane_test.exs` with recording `ssh` and `lane.start` scripts for two scratch hosts and a scratch canonical mirror; red with no hand-off. Then add the hand-off at the runner's turn boundary by design D1 and D2. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/hand_to_lane_test.exs` green. {tokens: 70000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the server worktree freed before the lane's agent starts
  Caught-by: `coding-loop/FR-844/S2` (no worktree to continue in on `s1`)
- [ ] 1.2 After 1.1, write `coding-loop/FR-847/S1` first in the same file; red with no event. Then emit `run_handed_to_lane` with its cost split. Verify: the file green. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the lane start time left out of the cost
  Caught-by: `coding-loop/FR-847/S1` (the figures do not sum to the wall time)

## 2. The thresholds and the person's word (target: hand-offs only when they pay, never a remote start)

- [ ] 2.1 After 1.1, write `coding-loop/FR-845/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/hand_to_lane_rule_test.exs` over stub readings and a stub clock; red with no rule. Then add the rule of design D3 to the watch, with the cap of two hand-offs per product per 24 h. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/hand_to_lane_rule_test.exs` green. {tokens: 45000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the 0.5 per core margin compared with the server's ceiling instead of its reading
  Caught-by: `coding-loop/FR-845/S2` (the case with `l1` lower by 0.3 hands off)
- [ ] 2.2 After 2.1, write `coding-loop/FR-846/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/remote_loop_word_test.exs` with recording stubs for every `ssh` and loop start command; red on the base, whose reaper returns any orphaned run to `waiting`. Then skip `handed_to_lane` in the reaper and add the hourly notice of design D4. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/remote_loop_word_test.exs` green. {tokens: 35000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reap.ex -- `handed_to_lane` runs reaped like `running` ones
  Caught-by: `coding-loop/FR-846/S1` (a turn starts on the server)

## 3. Visibility (target: the person sees each harness host's load and each run's hand-off)

- [ ] 3.1 Write `coding-loop/FR-847/S2` first in `packages/lagrange_loop/test/lagrange/loop/status_hosts_test.exs`; red with no `--hosts`. Then add it from the rule's readings. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/status_hosts_test.exs` green. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the lanes column printed from the local host for every host
  Caught-by: `coding-loop/FR-847/S2`

## 4. On the real hosts (person)

- [ ] 4.1 {person: person/001-name-the-local-harness-and-measure-hand-offs.md} Set `loop: [hand_to_lane: "130"]` (130 is the local harness of Lagrange and RESHER) for one product whose loop the person has started on another host, and leave it for two days. Verify: `mix lagrange.loop status --hosts` lists both hosts. {after: 2.2} {tokens: 3000} {no-behavior: a person step} {tier: standard}
- [ ] 4.2 After 4.1, record in design.md, `## Evidence`, with `MEASURED <date>`: each hand-off's cost split by step, cold against warm-slot lane starts, turn wall time on the server before and in the lane after, and every notice of `coding-loop/FR-846`, and propose the final cap of hand-offs per product per day. Oracle: a median warm hand-off over 480 s is a finding against D2; any loop start on a remote host not made by the person is a finding against `coding-loop/FR-846`. {after: 4.1} {tokens: 8000} {no-behavior: a measurement; no logic} {tier: standard}
