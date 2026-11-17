## 1. The owner of a red

- [x] 1.1 Write `gates/FR-035/S1` to `S3` first in `packages/gatehouse/test/gatehouse/step_owner_test.exs`, running a gate whose `registries` step passes with a scripted peak of 197 MB against a baseline row of 17 MB, through `mix gatehouse.run precommit --json`; red on `main`, where the last `registries` line says `passed`. Then add `owner` to `Gatehouse.Result`, the fix kind `{:person, command}` and its `fix_text/1`, the person fix in `held/2`, the second `on_result` call in `close/4` for each result the hold changed (design D1, D2), and `owner` in the JSON line of `Mix.Tasks.Gatehouse.Run`. Verify the three scenarios and the existing `gatehouse` memory and run tests pass. Oracle: the last JSON line for `registries` reads `failed` with owner `person` and a message holding `197 MB`; a hold that is not printed again leaves it `passed`. {tokens: 70000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/step_owner_test.exs test/gatehouse/memory_test.exs test/mix/tasks/gatehouse_run_test.exs test/gatehouse/environment_test.exs` (19 tests, S1 to S3 green; S1 red on the base, its last `registries` line `ok`).
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `close/5` did not land the held result again
  Caught-by: packages/gatehouse/test/gatehouse/step_owner_test.exs:77 -- "the memory hold prints its red as a JSON line owned by a person"
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `owner/1` gave `:agent` for a `{:person, command}` fix
  Caught-by: packages/gatehouse/test/gatehouse/step_owner_test.exs:102 -- "a failed step that declares a person's command is owned by the person"

## 2. A check that always names its red

- [x] 2.1 Write `coding-loop/FR-525/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs`, with recorded gate outputs as fixtures (the `registries` output of item 1 of design.md `## Evidence`, a two-step summary, a compile error, a Mix start failure); red on `main`, where each parses to the one finding "named no finding". Then change `Lagrange.Loop.Gate.parse/2` by design D3: the last JSON line per step wins, `owner` is read into each finding, the summary line and the compile marker are read in that order, and the rest ends `environment: :harness`; give `harness` its text in the runner's `machine/2`. Add the test that `packages/lagrange_loop/lib` holds no "named no finding". Verify the four scenarios and `packages/lagrange_loop/test/lagrange/loop/gate_test.exs` pass. Oracle: S1's check names step `registries` and no step `gate`; S4's runner outcome is `waiting` with 0 repairs. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_unnamed_red_test.exs test/lagrange/loop/gate_check_test.exs test/lagrange/loop/gate_remote_test.exs test/lagrange/loop/staging_test.exs test/lagrange/loop/runner_events_test.exs` (48 tests; the package holds no `gate_test.exs`, these are the tests that parse gate output). Three older assertions on the "named no finding" finding (`gate_environment_test.exs:54`, `:61`, `gate_log_test.exs:62`) wait for a person's edit.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `unnamed/1` read no summary line
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs:14 -- "the summary line names the step the memory hold turned red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `unnamed/1` ended an unread red with no environment
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs:42 -- "anything else is a harness fault with no finding"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- `last_per_step/1` kept the first JSON line of a step
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs:50 -- "a JSON line the memory hold printed again wins over the step's first line"
- [x] 2.2 Write `coding-loop/FR-524/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/person_red_test.exs` with the runner's scripted check and coder, and the watch's tick for S5; red while the runner sends the person-owned finding to a repair prompt. Then add the person-owned branch to `judge/8` and to the start of a task: park with the inbox item keyed `person-red:<change>:<step>` addressed to the person, and filter person-owned findings out of the prompts of `Prompt.repair/3` and the first prompt; make the watch skip the change while the item is open and the base and tree are unmoved. Verify the five scenarios pass. Oracle: no coder invocation is recorded in S1 and the inbox holds exactly one open item in S3. {tokens: 90000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/person_red_test.exs` (6 tests, S1 to S5 and the first prompt; all 6 red before the change), and the whole package suite (745 of 749, the three older parse assertions of 2.1 and the shared temp-dir check of `preflight_test.exs:110`, green alone).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `person_red/1` never found a person-owned red
  Caught-by: packages/lagrange_loop/test/lagrange/loop/person_red_test.exs:58 -- "a memory baseline red parks before a turn"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `agent_findings/1` kept the person-owned findings
  Caught-by: packages/lagrange_loop/test/lagrange/loop/person_red_test.exs:107 -- "the repair prompt carries the agent's finding and not the person's"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the item key named the task as well as the step
  Caught-by: packages/lagrange_loop/test/lagrange/loop/person_red_test.exs:89 -- "a second park on the same step opens no second item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `person_moved?/4` never saw the base move
  Caught-by: packages/lagrange_loop/test/lagrange/loop/person_red_test.exs:189 -- "the watch waits for the person until the base moves"

## 3. No gate on a tree that already holds its red

- [x] 3.1 Write `coding-loop/FR-526/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs`, with a scripted gate that counts its runs; red while every start runs the gate. Then add `Gatehouse.Environment.fingerprint/1` by design D4 and the `tree`, `base`, `env`, `outcome` and red `findings` fields to the `gate_run` event of `trace/5`, with no reuse yet. Verify S3 and S4 pass and `mix lagrange.loop log` still prints each gate run. Oracle: one more executable on a PATH directory changes the fingerprint; the same PATH and times keep it. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/red_reuse_test.exs test/lagrange/loop/gate_log_test.exs` (S3, S4 and the outcome test green, and `Log.text` prints each `gate_run`; the `gate_log_test.exs:52` failure is the older assertion of 2.1). The runner takes a `fingerprint:` function, by default `Gatehouse.Environment.fingerprint/1`, so a test names the machine; besides each PATH directory's time the fingerprint holds its entry count, since a time has one-second grain.
  Fault-injection: packages/gatehouse/lib/gatehouse/environment.ex -- `fingerprint/1` left out the PATH directories
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:62 -- "one more executable on a PATH directory changes the fingerprint"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `trace/5` recorded no `tree`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:78 -- "a red under another fingerprint runs the gate and records the key"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `outcome/2` never gave `red_person`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:119 -- "each gate run records its outcome"
- [x] 3.2 Write `coding-loop/FR-526/S1`, `S2` and `S5` first in the same file; red on `main`, where the gate runs again after each park and after a turn with no edit. Then add the lookup of design D5 behind `start_check/2` and before the check of `checked/7`, the `check_reused` event naming the reused event, and the park keyed `red-unmoved:<change>:<task>` for a task whose last run stalled on the reused verdict; a check on a `verify_host` is never reused. Verify the five scenarios of FR-526 and `coding-loop/FR-033` S5 pass. Oracle: the scripted gate's run count is 1 across 1.1's park and 1.2's start in S1. {tokens: 90000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/red_reuse_test.exs test/lagrange/loop/handoff_test.exs test/lagrange/loop/restart_session_test.exs test/host_parity_test.exs` (S1 to S5, the verify host and the not-stalled restart green; S1, S2 and S5 red before the change), and the whole package suite (755 of 758, the three older parse assertions of 2.1). The `check_reused` event names the reused `gate_run` by its `seq`, the key the parity check reads as a database id. The one ask of S5 is the run's own, which the park folds into its inbox item (`coding-loop/FR-363`); the key `red-unmoved:<change>:<task>` is recorded on the park's verdict, since a second inbox item would make two asks. A red `gate_run` also records `failing` and `gaming`, so a reused gaming red is still refused.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `reused/3` never found a recorded red
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:156 -- "the next task after a park reuses the red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `reused/3` read the database on a verify host
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:264 -- "a check on a verify host is never reused"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `recorded_red/1` took a red that exited 75
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:133 -- "a capped run on the same key runs the gate"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `red_unmoved?/4` did not compare the last run's last check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/red_reuse_test.exs:226 -- "a restart after a run that did not stall on that red starts a turn"

## 4. Where the gate time went

- [x] 4.1 Write `coding-loop/FR-527/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gate_spend_test.exs` with `gate_run` and `turn` events inserted for the day before; red while no `gate_spend` event exists. Then add `Lagrange.Loop.Status.gate_spend/1`, the daily pass of design D7 in `Lagrange.Loop.Watch`'s tick beside `prompt_adherence/2`, and the status line. Verify the three scenarios pass. Oracle: S1's line reads `71%` and `75%`; a pass that counts exit 75 as red changes the `capped` hours and fails S3. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_spend_test.exs test/lagrange/loop/prompt_adherence_test.exs` and the watch and status tests (S1 to S3 and the pure figures test green; red before the change, where `Watch.gate_spend/2` is undefined). The `gate_spend` event is its own once-a-day marker; `status` prints it as `Gate time DAY: green H h, ...; N% of gate time not green; M% of T coder turns made no edit`, and a turn with no `edited` field is not counted as one with no edit.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- `spent_outcome/1` counted exit 75 as `red_agent`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_spend_test.exs:81 -- "events from before this change count by their exit"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `gate_spend/2` did not read its marker
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_spend_test.exs:70 -- "once per day"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- the status line counted only `red_agent` as not green
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_spend_test.exs:42 -- "one day's figures"

## 5. A contract the diff does not touch

- [x] 5.1 Write `verification/FR-1309/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_untouched_test.exs`, with a fixture change requiring `chrome`, a product probe answering `false` and a fixture git history for the diffs; red while `--base` is an unknown switch. Then add `--base` to `Mix.Tasks.Gatehouse.Openspec.AshVerify` and the rule of design D6 to `Gatehouse.OpenSpec.AshVerify.grade/3`. Verify the five scenarios and the existing `ash_verify` tests pass. Oracle: S1 exits 0 with one warning line and S2 exits 3; a rule that ignores the diff makes S2 exit 0. {tokens: 60000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/ash_verify_untouched_test.exs` and the existing `ash_verify` tests (77 green; before the change S1 was red). The warning applies only when the missing capabilities and their not-run scenarios are the only reasons the change cannot be graded; the guarded paths are the change directory, the scenario test files and the resource module sources.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `untouched/3` ignored the diff
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_untouched_test.exs:97 -- "a touched change still cannot be graded"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `guarded/3` left out the resource module sources
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_untouched_test.exs:105 -- "a touched resource source still cannot be graded"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `untouched/3` warned on any cannot-grade reason
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_untouched_test.exs:140 -- "an unknown capability is never a warning"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ash_verify.ex -- `untouched/3` read the diff from `main` when no base was given
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ash_verify_untouched_test.exs:147 -- "no base keeps today's exit"

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-spending-gates-on-reds-a-turn-cannot-move --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
