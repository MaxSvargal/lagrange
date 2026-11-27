## Why

The owner asked on 2026-11-23: "we merged the accounts into loopops; the harness accounts need not be split, they can work together. Analyse, what are the best practices?" The approved change `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` (`deployment/FR-1520` to `FR-551`) answers the first half: one shared worktree owner and one operator. It must not be edited now that it is approved, so the second half is this change: the accounts still need separate least-privilege edges, a read-only database role and a narrow sudoers file, so that working together does not mean every agent turn holds root and the owner's writes. The pool sudoers today are written at `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:53`; the role pattern for a peer database login is at `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:31`. The measured access is in design.md, `## Evidence`.

This content was first written as an extension of the approved change (`~/orch/acctx-1123.patch` against `lane/accounts-1122` at 651164b821) and was never committed there; it moves here whole: `deployment/FR-570`, `deployment/FR-571`, their tasks, scenarios and design D4 to D6 (here D1 to D3).

### Best practices weighed (the owner's 2026-11-23 question)

- Kept: one owner of every worktree and one operator account (`deployment/FR-1520`, `deployment/FR-1521`, approved): mix, git and gates see one uid, and a second operator or account is a row, not a code change.
- Kept: a sign-in dir and an actor per account, so the audit trail still tells the accounts apart.
- Added: a read path that cannot write (`deployment/FR-570`) and a sudo scope that cannot become root (`deployment/FR-571`). Splitting the accounts further is not needed for either.
- Left out: a role per account in Postgres (one group role and member logins give the same read rights with one grant to audit), and removing `dev1` from group `sudo`: the owner's own shell is the person's decision (Non-Goals).

## What Changes

- **`deployment/FR-570`**: `lagrange_loop_reader` (suggested `lagrange_loop_reader`) makes a Postgres group role with CONNECT on the loop database and SELECT on its tables and nothing else, granted to a peer-authenticated login role of the operator and of each pool user.
- **`deployment/FR-571`**: each pool user gets a sudoers file of its own with only the `lagrange-as` targets of `lagrange_loop_pool_sudo_targets`; the role never leaves a blanket line in it, reports with a `warn:` line a blanket line elsewhere and a pool user in group `sudo`, and edits no file it does not own. Removing the blanket line and the group membership is a person step.

## Non-Goals

- Not the owner's own account: `dev1` stays in group `sudo`.
- Not an edit of `resher-dev` or any sudoers file the role does not own, and no sudoers edit on the host by an agent.
- Not a read grant on any database other than the loop's.
- No edit of the approved change `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator`; its requirements, tasks and contract stay as approved.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-host`: `deployment/FR-570` and `deployment/FR-571` (added).

## Impact

- App: lagrange_host.
- `packages/lagrange_host/priv/ansible/roles/loop_host`: new `tasks/reader.yml`, `tasks/pool_sudoers.yml` and `templates/loop-turn.sudoers.j2`, the defaults and the `main.yml` includes.
- Tests: `packages/lagrange_host/test/loop_host_reader_test.exs`, `packages/lagrange_host/test/loop_host_pool_sudoers_test.exs` (new).
- Operator: after the converge of the approved change's task 4.1, a person removes `dev2`'s blanket sudoers line and its membership in group `sudo` (task 3.1 here).

## Consumers

- None in code: the change is inside the lagrange_host `loop_host` role. A product's loop host converged by this role gets FR-570 only when its inventory names `lagrange_loop_reader`, and FR-571 for each pool user on its next converge (a pool user with no target in `lagrange_loop_pool_sudo_targets` has no sudoers line of its own).

## Metric

| Item | Baseline | Target |
|---|---|---|
| Pool users holding an `ALL` sudo line or group `sudo` on 130.17.17.61 | 1 (`dev2`, MEASURED 2026-11-23) | 0 after task 3.1 |
| Accounts that can read the loop database with a plain `psql` and no write right | 0 (MEASURED 2026-11-23) | the operator and each pool user |
