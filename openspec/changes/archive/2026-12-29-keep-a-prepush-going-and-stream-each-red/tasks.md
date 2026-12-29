## 1. Keep going by default (`testing/FR-1832`)

- [x] 1.1 Write `testing/FR-1832/S1` and `S2` first in `packages/gatehouse/test/gatehouse/keep_going_reds_test.exs` with stub steps run one after another, and `S3` in `gates_cheap_stop_test.exs` over the run of `testing/FR-1308/S1`; S1 and S3 red on the base, where the first red stops the run. Then read one switch, `Gatehouse.Reds.keep_going?/1` (true unless `GATEHOUSE_KEEP_GOING=0`), in the lane runner and in `Gatehouse.Gates.Cheap.stops?/1`, add `--stop-at-first-red` to `mix gatehouse.run`, hand each suite `GATEHOUSE_KEEP_GOING=0`, and set `GATEHOUSE_KEEP_GOING=0` in the tests that rely on the stop (design D1, D2). Verify S1 to S3 and the stop-rule suites. Fault-injection plan: read unset as stop; S1 fails. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/keep_going_reds_test.exs test/gatehouse/gates_cheap_stop_test.exs test/gatehouse/tests/red_stop_test.exs test/gatehouse/tests/risk_order_test.exs test/gatehouse/tests/partition_report_test.exs test/gatehouse/tests/prediction_test.exs test/gatehouse/tests/step_queue_test.exs test/gatehouse/tests/lanes_test.exs test/gatehouse/lanes_stop_queue_test.exs test/gatehouse/gates_test.exs` (93 tests green).
  Fault-injection: packages/gatehouse/lib/gatehouse/reds.ex -- `keep_going?/1` is true only for "1", the old default
  Caught-by: packages/gatehouse/test/gatehouse/keep_going_reds_test.exs:94 -- "by default every step runs past a red and the summary lists each red" (only the first step starts)
- [x] 1.2 Write `deployment/FR-257/S2` to `S4` first: S3 red on the base, where the settings hold 0. Then default `lagrange_loop_keep_going` to 1 and fall back to 1 in `files/lagrange-prepush`, and say so in its header and `packages/lagrange_host/README.md` (design D5). Verify S1 to S4. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_prepush_canary_test.exs --include local_play` (S1 to S4 green).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:692 -- the fallback is `:-0`
  Caught-by: packages/lagrange_host/test/loop_host_prepush_canary_test.exs:269 -- "the settings keep going and so does the prepush unit, also when they hold no key"
- [x] 1.3 Narrow `testing/FR-1308` to a run that stops at its first red (scr/001) and test its S3 in `packages/gatehouse/test/gatehouse/keep_going_reds_test.exs`. Verify the file. {tokens: 5000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/keep_going_reds_test.exs` (5 tests green).
  Fault-injection: packages/gatehouse/lib/gatehouse/reds.ex:26 -- the flag keeps a `GATEHOUSE_KEEP_GOING` the environment holds
  Caught-by: packages/gatehouse/test/gatehouse/keep_going_reds_test.exs:128 -- "--stop-at-first-red stops a run whose environment keeps going"

## 2. Say and record each red (`testing/FR-1833`)

- [x] 2.1 Write `testing/FR-1833/S1` and `S2` first in `packages/gatehouse/test/gatehouse/keep_going_reds_test.exs`, with a slow later step that reads the record while it runs; red on the base, where no record exists. Then add `Gatehouse.Reds.reset/1`, called by `Gatehouse.Gates.main/3`, and `Gatehouse.Reds.record/2`, called by `red_first/4` as each red lands (design D3, D4). Verify S1 and S2. Fault-injection plan: hold the record until the run ends; S1's slow step reads nothing. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/keep_going_reds_test.exs` (4 tests green).
  Fault-injection: packages/gatehouse/lib/gatehouse/reds.ex -- `record/2` prints the line but appends no row
  Caught-by: packages/gatehouse/test/gatehouse/keep_going_reds_test.exs:128 -- "a red is said and recorded before the run ends" (the slow step reads an empty file)
- [x] 2.2 Write `testing/FR-1833/S3` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, with a seat mix that writes a record and fails, run twice; red on the base, where the ignored record does not come back. Then force-add `.gatehouse/reds.jsonl` and `.gatehouse/.gitignore` to the tree `lagrange-mix-seat` sends back, and in `lagrange-mix` remove the local untracked copies the patch adds before applying it (design D4). Verify S3 and the shim's suite. Fault-injection plan: drop the force-add; the record never comes back. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` (14 tests green).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix-seat -- the force-add of the record is dropped
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:216 -- "the record of reds of a seat run comes back, replacing the last one, and git sees none"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the local copies are not removed before the patch applies
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:216 -- the same test (the second run does not apply)

## 3. The lane protocol

- [x] 3.1 {no-behavior: skill text} In `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`, "Gates": start a prepush or precommit dry run in the background with its output in a file, read `.gatehouse/reds.jsonl` or grep `^gatehouse: red` every few minutes, fix each red while the run goes on, rerun only the red steps with `mix gatehouse.step NAME`, then the final run; `--stop-at-first-red` for a task that wants one red at a time. "Harness" names that run as the one exception to a foreground gate call. Verify `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs test/skills_install_test.exs`. {tokens: 8000} {tier: standard}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate keep-a-prepush-going-and-stream-each-red --strict` and `mix precommit`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
