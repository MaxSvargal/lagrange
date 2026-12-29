## 1. The tests that describe a replaced behaviour

- [ ] 1.1 Correct the seven red test files of the loop to the requirement each names. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test` on the seven files named below is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/commands.ex -- `migrate` loses `mcp: false`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/commands_test.exs -- "each MCP tool describes every switch its command takes"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/store/item.ex -- an item seen again is not counted
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_silent_test.exs -- "a skipped unit opens one item naming the last pass, the result and the journal"
  Fault-injection: packages/lagrange_loop/priv/steward.example.exs -- an entry acts with `:approve`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_policy_test.exs -- "the shipped example policy reads, and allows only the actions of a known entry"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- the reason of a parked task reads "held by"
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_schedule_test.exs -- "a change a parked loop holds waits on that loop and is not started"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- a slot whose directory is gone counts as no worktree
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs -- "an owner file whose directory is gone frees its slot and the other slots return"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- a check that raised closes its items
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_tick_steps_test.exs -- "a pass whose check raises keeps the items that check opened"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/units.ex -- `:refused` is no outcome by design
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_unit_success_test.exs -- "the unit that delivers an answer takes the outcome codes as success"

- [ ] 1.2 Correct the plugin's tests and the skill texts they judge. {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin test/gatehouse/open_spec/friction_record_test.exs test/gatehouse/open_spec/skills_name_the_catalog_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh -- the warning does not say the commit has a red verdict
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs -- "the base branch is graded as before"
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh -- `readonly: blocked` is not read
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/friction_record_test.exs -- "a commit the plugin's precommit hook blocks appends one row"

## 2. The scenarios without a tag

- [ ] 2.1 Tag the test that proves each of the eight scenarios. {tokens: 10000} {tier: standard}
  Verify: `mix gatehouse.openspec.check` exits 0 and the tagged tests are green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- a READY lane counts as ended
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs -- "every pass removes an ended lane's build caches, however new, and nothing of another lane"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- a landed hand-back ends the lane's claim
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_lapse_merged_test.exs -- "a landed hand-back keeps the claim of a lane that works on, until its time"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/handbacks.ex -- a branch no report hands back alerts
  Caught-by: packages/lagrange_loop/test/lagrange/loop/handbacks_test.exs -- "a branch without a hand-back in its lane's report alerts nobody"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- a running pass reads as a late timer
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- "a timer whose pass still runs past two periods says so and asks for no restart"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the item counts one waiting run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs -- "the runs that wait for room share one item with the host's figures"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- a closed ask is not dropped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_ask_rules_test.exs -- "closed asks cost a pass no read of the database"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a reading runs outside the cache
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_base_reads_test.exs -- "a first reading of the base opens each file of the view once"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/contract.ex -- a kept parse is never read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_base_reads_test.exs -- "a restarted watch parses the metadata of a changed change alone"
