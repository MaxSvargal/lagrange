## 1. Approve on a detached HEAD

- [x] 1.1 Write `coding-loop/FR-732/S1` first in `packages/lagrange_loop/test/lagrange/loop/approve_detached_test.exs`, with a fixture repository detached at a local `main` that has no remote and a draft `c1` awaiting approval. It is red on the base, which commits on the detached `HEAD`. Then add the remote check of design D2 before the first `decide` in `approve/2` of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, with the refusal text. Oracle: a check placed after the decide loop leaves a recorded decision on `c1` in S1. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/approve_detached_test.exs` green.
- [x] 1.2 After 1.1, write `coding-loop/FR-730/S1`, `S3` and `coding-loop/FR-732/S2` first in the same file, with a bare repository as `origin` (S1) or `server` (S2). S1 is red on the base, which pushes nothing. Then add the branch, the push, the way back and the output lines of design D3. Oracle: a way back that runs `git checkout approve/<sha8>` leaves `HEAD` on the branch in S1; a remote taken from `origin` alone pushes nowhere in S2. {after: 1.1} {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/approve_detached_test.exs test/lagrange/loop/item_decision_test.exs` green.
- [x] 1.3 After 1.2, write `coding-loop/FR-730/S2` first in the same file, with a bare `origin` whose `pre-receive` hook exits 1. It is red while a failed push raises before the way back. Then keep the branch and the decisions, check out the earlier commit, print the retry push and exit 1. Oracle: a failed push that calls `Decide.undecide/2` clears the decision on `c1` in S2. {after: 1.2} {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/approve_detached_test.exs` green.

## 2. The approved lists

- [x] 2.1 Write `coding-loop/FR-731/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/approved_on_base_test.exs`, with a fixture checkout detached at `main` plus one local commit approving `c1`, and `c2` approved on `main`. S1 is red on the base, which lists `c1` under `Approved:`. Then add `Watch.approved_on_base/2` and the `:name` option of `Watch.view/3` by design D4, and call it from `Status.approved/1` and `Orchestrator.approved/1`. Oracle: a base view in the `watch` worktree moves that worktree's `HEAD` during `status`, which the test reads before and after. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/approved_on_base_test.exs test/lagrange/loop/status_test.exs test/lagrange/loop/orchestrator_test.exs` green.
- [x] 2.2 After 2.1, write `coding-loop/FR-731/S3` in the same file, with the stub units of the watch tests and room for two loops. It is green on the base, which already reads `base^{commit}`; it guards that read. Oracle: a tick that passes the root to `Watch.read/2` starts a loop for `c1`. {after: 2.1} {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/approved_on_base_test.exs` green.

## 3. The converge

- [x] 3.1 Write `deployment/FR-523/S1` to `S3` first in `packages/lagrange_host/test/loop_host_checkouts_test.exs`, next to `deployment/FR-253`, with a clean checkout detached at a commit no ref holds. S1 is red on the base, which leaves no ref. Then add the kept ref and the warning of design D5 to the detach step of `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`. Oracle: a check that keeps every detached `HEAD` without `--contains` writes a ref in S2; one that writes `refs/heads/kept/<sha12>` breaks `deployment/FR-253/S6`. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_checkouts_test.exs` green.

## 4. Gates and the real host

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-an-approval-made-on-a-loop-host --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 3.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 4.2 After 4.1 lands and dev1's loop runs a pin that includes it, approve one draft in `~/loops/resher` and record MEASURED in `docs/agents/measurements.md`: the mirror's `approve/<sha8>`, the checkout's `HEAD` after it, the wall time of `mix lagrange.loop status` there before and after the base view, and whether the next converge printed a `refs/kept` warning. Verify the row names the host and the time. {after: 4.1} {no-behavior: a measurement; the logic is graded by 1.1 to 3.1} {tokens: 10000} {tier: standard}
