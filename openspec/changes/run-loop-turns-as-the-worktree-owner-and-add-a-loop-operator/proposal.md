## Why

The owner asked on 2026-11-22: "sort out the builds made under two accounts; make a user who has access to both accounts and to any others that get added".

### Evidence, MEASURED 2026-11-22 on 130.17.17.61

- The inventory row `lagrange_loop_claude_accounts: [{name: dev1, turns: 10}, {name: dev2, user: dev2, turns: 10}]` makes the `dev2` account's turns run as uid `dev2` (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/account.yml:40`, `lagrange_acct_other`; `Lagrange.Loop.Accounts` puts `:as` on the request and `Lagrange.Loop.Agent.Cli` runs `sudo -n lagrange-as dev2`), in worktrees under `/home/dev1/loops/_loop/worktrees/{lagrange,resher}/<id>` that `dev1` owns.
- Files under `worktrees/*/*/_build` and `worktrees/*/*/deps` not owned by `dev1`, counted by owner with `find ! -user dev1` as `dev2`: **227 896, every one owned by `dev2`**. The 109 worktree directories are all owned by `dev1`.
- `/home/dev1/loops/_loop/gates/327036e3-precommit-0eade5e.log` line 163: `** (File.Error) could not touch ".../worktrees/lagrange/327036e3/_build/test/lib/ecto/ebin": not owner`, reported by the router as `route: check-178 refused the run (exit 1); running here`.
- A shared group does not fix it: `utime` with an explicit time and `chmod` need the owner. The path above is `dev2:resher 2775` and still fails (`fix-seven-loop-and-lane-gaps-found-on-1116`, Evidence for `coding-loop/FR-514`, measured the same day: 29 worktrees affected).

### Open drafts matched

- `cut-the-orchestrators-load-found-on-1122` (branch `draft/lessons-1122`, not on `main`), group 7, `deployment/FR-547` "a delegate account drives the loop without its secrets": closest, but it does not fit. It serves delegates through the loop's socket (`coding-loop/FR-757`, its task 2.1) as actor `delegate`, with no read access to the loop's env file; the owner's ask here is an account that acts as the owner and every Claude account through `lagrange-as`, which reads that file by design, and records actor `orchestrator`. The two can live side by side: when FR-547 lands, its socket path can replace `lagrange-loopops` for the loop verbs.
- `fix-seven-loop-and-lane-gaps-found-on-1116`, `coding-loop/FR-514`: a pool user's turn repairs group bits and, in the uncommitted extension on `draft/route-178-1122`, builds into `_build/pool-<user>` and reruns a gate after an owner-run removal. This change removes the cause for every row without `as_user`; FR-514's build root stays the fallback for a row with `as_user: true` and is not duplicated here.

## What Changes

- **`deployment/FR-1520`**: a Claude account row naming another `user` runs its turns as the loop owner with its own sign-in dir; only `as_user: true` keeps a turn as that user. New var `lagrange_loop_turn_users`; `lagrange_loop_pool_users` is unchanged, so group, docker, browser, scratch and the pool sudoers stay as they are.
- **`deployment/FR-1521`**: `lagrange_loop_operator` (suggested `loopops`) makes a loop operator account: loop group, `authorized_keys` from `lagrange_loop_operator_keys`, sudoers lines for `lagrange-as` per account of `lagrange_loop_operator_targets` and for the new wrapper `lagrange-loopops`, which runs `status`, `inbox`, `answer`, `priority` and `decide` as the owner with `GATEHOUSE_ACTOR=orchestrator` and refuses the rest. No production key, no deploy rights.
- **`deployment/FR-1522`**: the new helper `lagrange-worktree-owners` and the task `worktree_owners.yml` give foreign `_build` and `deps` paths back to the worktree's owner on each converge.

## Impact

- App: lagrange_host.
- `packages/lagrange_host/priv/ansible/roles/loop_host`: `defaults/main.yml`, `tasks/account.yml`, `tasks/main.yml`, `tasks/repo.yml`, new `tasks/operator.yml`, `tasks/worktree_owners.yml`, `templates/loop-operator.sudoers.j2`, `files/lagrange-loopops`, `files/lagrange-worktree-owners`.
- Tests: `packages/lagrange_host/test/loop_host_turn_owner_test.exs`, `loop_host_operator_test.exs`, `loop_host_worktree_owners_test.exs`.
- Operator: after the converge, the `dev2` account signs in once under `dev1`: `CLAUDE_CONFIG_DIR=/home/dev1/.config/lagrange/claude/dev2 claude /login`, as `dev1` (the converge prints it). Until then the loop runs on the `dev1` account alone.

## Consumers

- None in code: the change is inside the lagrange_host `loop_host` role and its scripts. A product's loop host converged by this role gets FR-1520 on its next converge (a row naming another `user` runs as the owner unless it adds `as_user: true`) and FR-1521 only when its inventory names `lagrange_loop_operator`.
