## 1. One run per repository and branch

- [ ] 1.1 Write `deployment/FR-393/S1` to `S5` first in `packages/lagrange_host/test/loop_host_prepush_branch_test.exs`, with the stub bins of `loop_host_prepush_queue_test.exs` (a fake `systemctl` that reports chosen units active, a fake queue) and two `prepush-REPO.env` files sharing one logs directory; red while a sibling start runs and a same-sha start deletes the log. Then add the `.repo` file and `live_runs` by design D1, the same-sha attach before any `rm -f` by design D2, the sibling refusal inside `acquire`, and `--supersede` by design D4 in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush`. Verify S1 to S5 and the existing `loop_host_prepush_test.exs`, `loop_host_prepush_queue_test.exs` and `loop_host_prepush_repos_test.exs`. Fault-injection plan: key `live_runs` by branch alone; S4 fails. Second: run the attach check after the queue path's `rm -f`; S3's 200-line check fails. Oracle: a helper that refuses every second start of a branch passes S1 and fails S3. {tokens: 45000}

## 2. A wait survives its caller

- [ ] 2.1 Write `deployment/FR-394/S1` to `S4` first in `loop_host_prepush_branch_test.exs`; red while `--attach` is not an option. Then add `--attach [REPO] BRANCH` by design D3 and its usage line. Verify S1 to S4. Fault-injection plan: pick the oldest branch file; S2 fails on A's handle. Second: remove the exit file at the end of `--wait`; S1's second wait fails. Oracle: an attach that only prints the handle passes S4 and fails S2's exit 0 after B ends. {tokens: 30000}

## 3. Docs and skill

- [ ] 3.1 Add `--supersede` and `--attach` to the helper's header comment, to `packages/lagrange_host/README.md` and to the orchestrator skill's prepush reference. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: docs and skill text} {tokens: 10000}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-one-prepush-per-branch-and-reattach-its-wait --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
