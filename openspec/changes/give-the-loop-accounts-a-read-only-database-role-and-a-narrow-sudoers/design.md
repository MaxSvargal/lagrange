## Context

The approved change `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` makes one worktree owner (`deployment/FR-1520`), a loop operator (`deployment/FR-1521`) and a repair of foreign `_build` and `deps` paths (`deployment/FR-1522`). This change adds the two least-privilege edges that change left open. Read before choosing: `tasks/checkouts.yml` (pool sudoers), `tasks/steward.yml` (peer database login), `tasks/operator.yml` and `templates/loop-operator.sudoers.j2` once the approved change is built, and the `toolchain` role's `lagrange-as`.

## Evidence

MEASURED 2026-11-23 on 130.17.17.61:

- As `dev2`: `psql -d lagrange_loop_dev1 -c "select 1 from items limit 1"` prints `ERROR:  permission denied for table items`; `select has_table_privilege('dev2','items','select')` is `f`. The roles of `pg_roles` are `dev1` and `dev2` (login, CREATEDB, not superuser), `lagrange-steward` and the product roles; no role holds read-only access. An orchestrator triage agent therefore had no sanctioned way to read the inbox and read the loop through `lagrange-as dev1` instead.
- As `dev2`: `sudo -n grep -h dev2 /etc/sudoers.d/*` prints `dev1 ALL=(root) NOPASSWD: /usr/local/bin/lagrange-as dev2 *` and `dev2 ALL=(ALL:ALL) NOPASSWD: ALL`. `id dev2` is `groups=1002(dev2),27(sudo),1000(resher)`, and `getent group sudo` is `sudo:x:27:dev1,dev2`. The files of `/etc/sudoers.d` are `README`, `lagrange-loop-pool`, `lagrange-serve`, `lagrange-steward`, `resher-dev`, all root `0440`; the role writes `lagrange-loop-pool` (the owner's `lagrange-as` lines, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml:53`) and not a line for `dev2`.
- Agent turns run `claude --dangerously-skip-permissions`, so every process a turn starts, as `dev2` or after FR-549 as `dev1`, can run `sudo -n` without a password: a turn has root, and any limit the role sets (the reader role, the operator's sudoers, a person-only verb) can be undone from inside a turn. A narrow reader role holds only if the same account has no blanket sudo.

## Decisions

### D1. One group role, member logins, SELECT only (FR-570)

Options: (a) a group role `lagrange_loop_reader` holding CONNECT, USAGE and SELECT, granted to the peer login of each account; (b) SELECT granted straight to each account's login; (c) `pg_read_all_data`. Chosen (a): the grants sit in one place, a new pool user costs one membership, and the audit is one `\du` line. (c) reads every database the role can connect to, and (b) repeats the grant per account. The login roles use peer authentication, as `lagrange-steward` does (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:31`): a role named for the Unix account, `LOGIN` with no password; one that exists (`dev1` and `dev2` do, with CREATEDB) keeps its attributes and only gains membership. Default privileges for tables the owner creates keep new tables readable after a migration, as the steward's task does for its row access. The reader gets no INSERT, UPDATE, DELETE, TRUNCATE, CREATE or REFERENCES, no sequence rights and no attribute. The inbox read stays `lagrange-loopops inbox` for the verbs that need the loop's code; the role is for a plain `psql` read, such as a triage query.

Cost and edge: the loop database holds the loop's items, asks and run rows; task 1.1 reads the table list and column names for a credential column and names any such table as excluded in the test before the grant is written. Because a turn has root today, the role means nothing until D2 is done.

### D2. A pool user's sudo is a file of its own, never a blanket (FR-571)

Options: (a) the role writes one file per pool user from an inventory list of `lagrange-as` targets, rewrites it whole each converge, and only reports a blanket line elsewhere; (b) the role also edits or deletes the other sudoers files; (c) leave it to the person. Chosen (a). The blanket line for `dev2` is in a file this role does not own, and an edit there could lock the person out of the host, so the role reads (as root, read only) and reports with a `warn:` line, and the person removes it with the member of group `sudo` (task 3.1). A file written whole by the role holds no blanket line by construction, which is the "removes a blanket line it finds in its own file" rule. The docker access a turn needs is the `docker` group (`docker.yml`), not sudo; after FR-549 a turn runs as the owner, so the default target list is empty and the file is removed. A warning, not a failure, follows the user rule: the converge stays green while the person step is open.

### D3. Order of the person steps

The converge of the approved change's task 4.1 first, with this change built so the new warn lines name what is left; then task 3.1 here removes the blanket line and the group membership; then task 3.2 reads both roles back. Reversing 3.1 and the converge would leave the pool user with no `lagrange-as` line it needs.

### D4. A new change, not an edit of the approved one

The content was written first as an extension of the approved change on `lane/accounts-1122`, whose tip had a real `proposal_checks` red that only an amend could fix. The approved change is now on `main` and is not edited; this change depends on it and cites its ids, and its own tasks name their order against the approved change's tasks in text, since `{after:}` reads tasks of the same change.

## Risks

- A pool user whose shell relied on the blanket line (a manual `sudo` for apt or systemd) loses it at task 3.1; the person reads the warn lines first.
- Role tests read the role's YAML, templates and scripts; the grants were checked once by a read-only `pg_roles` and `has_table_privilege` read on 130.17.17.61 and are read back after the converge (task 3.2).
- Role tests that run plays (`:local_play`) are refused on a converged host (`deployment/FR-304`), so the tests here read the role's YAML and run its scripts directly.
