## 1. The bounded prune (`testing/FR-12283`)

- [ ] 1.1 Judge, act and report one worktree at a time from one listing of the base; `GATEHOUSE_PRUNE_BUDGET_SECONDS` with a kept place; the seat run shares it and streams. {tokens: 60000} {tier: standard}
  Verify: `mix test test/gatehouse/worktrees_prune_test.exs test/mix/tasks/gatehouse_lanes_prune_test.exs test/mix/tasks/gatehouse_seat_install_test.exs` in `packages/gatehouse`.
  Implemented on lane lgprune-1231 and left unticked while the change is a draft.
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees/prune.ex -- the kept place is ignored
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "a spent budget leaves the rest, names how many and starts there next time"
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees/prune.ex -- the spent budget does not halt
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "a spent budget leaves the rest, names how many and starts there next time"
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees.ex -- every lane is judged before the first is acted on
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "each worktree is judged after the one before it is reported"
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees.ex -- the base is listed for each lane
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "one listing of the base and of the branches serves every lane"
  Fault-injection: packages/gatehouse/lib/gatehouse/seat/prune.ex -- a repository gets all that is left
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_seat_install_test.exs -- "the repositories share the budget and each still to run gets its part"
  Fault-injection: packages/gatehouse/lib/gatehouse/seat/prune.ex -- the output is collected, not streamed
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_seat_install_test.exs -- "the prune of a repository prints as it runs, with its budget"
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.lanes.prune.ex -- the budget of the environment is not passed
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_lanes_prune_test.exs -- "the budget of the environment bounds a run, which still succeeds"
- [ ] 1.2 Untracked build output is not work; only a directory this account may not write is emptied as its owner, under build output alone. {tokens: 40000} {tier: standard}
  Verify: `mix test test/gatehouse/worktrees_prune_test.exs` in `packages/gatehouse`.
  Implemented on lane lgprune-1231 and left unticked while the change is a draft.
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees.ex -- untracked `_build` counts as work
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "untracked build output is not work and goes with a landed lane"
  Fault-injection: packages/gatehouse/lib/gatehouse/worktree_removal.ex -- the group write bit is not honoured
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "another account's files in directories this account may write keep no lane"
  Fault-injection: packages/gatehouse/lib/gatehouse/worktree_removal.ex -- a sealed directory outside build output is emptied too
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs -- "a tracked directory this account may not write keeps the lane whole"

## 2. Failed units the loop does not name (`coding-loop/FR-12477`)

- [ ] 2.1 Collect every failed transient `lagrange-*` unit and raise an inbox item for one the loop does not name. {tokens: 20000} {tier: standard}
  Verify: `mix test test/lagrange/loop/watch_collect_units_test.exs` in `packages/lagrange_loop`.
  Implemented on lane lgprune-1231 and left unticked while the change is a draft.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/units.ex -- no item is raised
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_collect_units_test.exs -- "a failed unit nobody names becomes an inbox item with its reason and is reset"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/units.ex -- only the loop's own prefixes are collected
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_collect_units_test.exs -- "a failed unit nobody names becomes an inbox item with its reason and is reset"
