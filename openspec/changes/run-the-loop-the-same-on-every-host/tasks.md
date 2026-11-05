## 1. Host profile

- [x] 1.1 Write `coding-loop/FR-140/S1` and `S2` first in `test/host_profile_test.exs`, then add the profile reader in `lagrange_loop`: the path from `LAGRANGE_LOOP_HOST` or the XDG default, the eight keys with their defaults, a refusal naming any other key and the file; verify S1 and S2 pass; oracle: accepting unknown keys with a warning instead of refusing passes S2 and fails S1.
  Verify: `cd packages/lagrange_loop && mix test test/host_profile_test.exs`; S1 at :32 drives `mix lagrange.loop watch` and `run` through the task's dispatcher, S2 at :49 reads `status --json`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex -- closed/2 lets every key through and values/2 keeps only the eight keys, so `repairs` is dropped silently
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs:40 -- "a profile holding a behaviour key refuses the watch, naming the key and the file"
- [x] 1.2 Write `coding-loop/FR-140/S3` first, then let `lanes`, `plan`, `weekly_tokens` and `reserve` from the profile replace the `loop:` values on that host and print the profile block in `status --json` and `status`; verify S3; oracle: reading `lanes` from `loop:` only reports lanes 3 and S3 fails on both its report and its turn count.
  Verify: `cd packages/lagrange_loop && mix test test/host_profile_test.exs`; S3 at :71 reads `status --json` and `status`, then runs two loops on one machine root with `lanes: 1`; the whole package passes (65 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex -- budgets/2 never looks at the profile's given values, so `lanes` comes from `loop:` only
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs:82 -- "a profile's lanes replace the loop: lanes on that host, in status and in the turns"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- config/2 reads `Config.load/1` without `HostProfile.on_host/2`, so the turns run under `loop: [lanes: 3]`
  Caught-by: packages/lagrange_loop/test/host_profile_test.exs:109 -- "a profile's lanes replace the loop: lanes on that host, in status and in the turns"

## 2. Service unit

- [x] 2.1 Write `coding-loop/FR-141/S1` and `S2` first in `test/service_unit_test.exs` with a temporary home directory, then make `mix lagrange.loop setup` write the `launchd` plist or the `systemd` user unit from the profile, or nothing on `none`, and print the unit's path and the enabling command without running it; verify S1 and S2; oracle: adding `--detach` to the unit's command fails S1 on the command, and calling `systemctl` from `setup` fails S1 on the stub's record of service-manager calls.
  Verify: `cd packages/lagrange_loop && mix test test/service_unit_test.exs`; S1 at :51 runs `mix lagrange.loop setup` on a `systemd` profile with a temporary home and recording `systemctl`, `launchctl` and `loginctl` stubs first on `PATH`; a `launchd` test at :107 reads the plist; S2 at :142 on `none`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/service_unit.ex -- the unit's command gains `--detach`
  Caught-by: packages/lagrange_loop/test/service_unit_test.exs:75 -- "on a systemd host, setup writes one user unit running watch and enables nothing"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/service_unit.ex -- write/2 runs `systemctl --user daemon-reload` from the unit's `PATH` after writing the unit
  Caught-by: packages/lagrange_loop/test/service_unit_test.exs:104 -- "on a systemd host, setup writes one user unit running watch and enables nothing"

## 3. Thin prompts and role skills

- [x] 3.1 Write `coding-loop/FR-143/S1` and `S2` first in `test/role_prompt_test.exs`, then build every role's prompt from the field struct of design D4, with the stop rules and the escalation rule as one line each; verify S1 and S2, and that the rendered fixed text of each role is at most 25 lines; oracle: moving the closing note's instructions from the skill into the coder's fixed text fails S2 naming the first added line.
  Verify: `cd packages/lagrange_loop && mix test test/role_prompt_test.exs`; S1 at :51 renders a coder's first prompt with skill `openspec-apply-change`, change C and batch 2.1, 2.2; S2 at :97 checks every role's fixed text, with and without a skill, against the field patterns, the stop-rule counts and 25 lines; S3 at :116 renders the reviewer's prompt under a `local` and a `staging` profile; the whole package passes (71 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex -- the coder's fixed text gains the closing note's instructions as a line of its own
  Caught-by: packages/lagrange_loop/test/role_prompt_test.exs:97 -- "every role's fixed text holds only the fields, at most 25 lines"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex -- the coder's fixed text gains the line "Prefer small functions."
  Caught-by: packages/lagrange_loop/test/role_prompt_test.exs:51 -- "a coder's first prompt opens with the skill, then the fields in order, then the handoff"
- [x] 3.2 Write `coding-loop/FR-144/S1` to `S3` first in `test/role_skill_test.exs` with a fixture plugin directory and a fixture worktree, then resolve skills from `.claude/skills/` and from the plugins the project settings enable, invoke plugin skills by qualified name, give the reviewer `review:` (default `lagrange-reviewer`), refuse a start with no `lagrange-lane-protocol`, and write the skill run event with source and hash; verify S1 to S3; oracle: hashing `SKILL.md` alone passes S3 only when the added line is in `SKILL.md`, so S3's fixture adds it under `references/` and fails that build.
  Verify: `cd packages/lagrange_loop && mix test test/role_skill_test.exs`; S1 at :41 resolves `lagrange-reviewer` from a directory-marketplace gatehouse-openspec 0.1.0 the fixture settings enable and renders the reviewer's first line and tools; S2 at :65 starts a run in a checkout with no `lagrange-lane-protocol`; S3 at :77 runs two one-task sessions with a line added under `references/` between them; the whole package passes (74 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/skills.ex -- hash/1 reads `SKILL.md` alone instead of every file under the skill's directory
  Caught-by: packages/lagrange_loop/test/role_skill_test.exs:111 -- "a line added under the skill's references between two sessions changes its hash"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- the `lagrange-lane-protocol` check is left out of run/2
  Caught-by: packages/lagrange_loop/test/role_skill_test.exs:68 -- "a start without lagrange-lane-protocol refuses before any paid turn"
- [ ] 3.3 Make the runner's task commit call the shared task commit function of `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-145`) with `GATEHOUSE_ACTOR=runner`; verify `coding-loop/FR-002/S4` still passes and a task commit's subject and trailers equal the function's output for the same change and task; oracle: a runner commit message built in `lagrange_loop` instead differs in the `Task:` trailer and fails the equality.

## 4. Parity check

- [ ] 4.1 Add under `test/support/` the stub agent CLI replaying recorded `stream-json` sessions, the stub `mix host.deploy`, and a service-manager stub that records the unit and runs its command in a temporary directory; verify a plain test runs the fixture change to a landing under each stub; oracle: a stub CLI that ignores the session's prompt cannot fail `coding-loop/FR-143/S3`, so the stub records the prompt bytes it received and the test asserts them.
- [ ] 4.2 Write `coding-loop/FR-142/S1` to `S3` in `test/host_parity_test.exs`: the comparator over the records design D3 lists, the closed host field list, a failure naming the first differing record and field; verify S1 to S3; oracle: normalising whole run events instead of their host fields passes S2's planted `repairs` difference, so S2 fails that build.

## 5. Change request and gates

- [ ] 5.1 Put SCR-001 of `run-a-change-through-a-coding-loop` (a plugin's skill counts as present) to the owner and apply the decision as that SCR's template says; verify `coding-loop/FR-002/S2` and `S3` pass under the decided text; oracle: a worktree with the skill only in an enabled plugin gets the built-in text under the old reading, which `coding-loop/FR-144/S1` catches.
- [ ] 5.2 Run `openspec validate run-the-loop-the-same-on-every-host --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `mix precommit`; verify each passes or reports only findings that fail on the base alone; oracle: a scenario id of this change missing from `proposed/contract.yaml` fails `mix openspec.check`.
