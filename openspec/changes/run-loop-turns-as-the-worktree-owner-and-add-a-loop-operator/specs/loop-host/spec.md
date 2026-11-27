## ADDED Requirements

### Requirement: `deployment/FR-1520` - one account writes each loop worktree

A row of `lagrange_loop_claude_accounts` that names a `user` other than the loop owner SHALL run its turns as the loop owner, with a sign-in dir of its own under the owner's home (`~/.config/lagrange/claude/<name>` unless the row names `dir`), so every process a turn starts in a loop worktree (the agent CLI, its compiles, deps fetches and gates) runs as the worktree's owner. Only a row with `as_user: true` SHALL run its turns as that user through `lagrange-as`. The user a row names SHALL still be checked to exist, stay a pool user and keep the loop group.

#### Scenario: a second account's turns run as the owner {#deployment/FR-1520/S1}
- **GIVEN** owner `dev1` and rows `{name: dev1}`, `{name: dev2, user: dev2}` and `{name: dev3, user: dev3, as_user: true}`
- **WHEN** the role computes the profile's account rows
- **THEN** the `dev2` row names a dir under `dev1`'s home and no `user`, the `dev3` row names `user: dev3`, and the turn users are `[dev3]` while the pool users are `[dev2, dev3]`

### Requirement: `deployment/FR-1521` - a loop operator account acts for the orchestrator's delegated agents

When `lagrange_loop_operator` names an account, the loop_host role SHALL make it, in the loop group, with no key of its own made, and SHALL write sudoers lines, NOPASSWD, that let it run only `lagrange-as ACCOUNT ...` and `lagrange-as -n ACCOUNT ...` for each account of `lagrange_loop_operator_targets` that exists on the host, and the loop command wrapper `lagrange-loopops`. The targets SHALL be the loop owner, every `user` and `name` of `lagrange_loop_claude_accounts` and the pool users, recomputed on each converge, so an account added to that list is covered with no other edit. Its `authorized_keys` SHALL hold `lagrange_loop_operator_keys` when that list is not empty; the role SHALL refuse a private key there and commit none. With no operator named the role SHALL remove the sudoers file. `lagrange-loopops REPO VERB` SHALL run `mix lagrange.loop VERB` as the loop owner in its checkout of `REPO`, with the row's env file read and `GATEHOUSE_ACTOR=orchestrator`, for `status`, `inbox`, `answer`, `priority` and `decide` only, adding `--by orchestrator` to the last three; any other verb and a caller's own `--by` SHALL be refused with exit 1, a line naming it and the actor, and nothing run. `lagrange-loopops repair` SHALL run `deployment/FR-1522` over the owner's loop roots.

#### Scenario: the sudoers lines follow the account list {#deployment/FR-1521/S1}
- **GIVEN** operator `loopops`, owner `dev1` and rows `{name: dev1}`, `{name: dev2, user: dev2}`
- **WHEN** the role renders the operator's sudoers file
- **THEN** it holds `lagrange-as dev1 *`, `lagrange-as -n dev1 *`, the same two for `dev2`, and `lagrange-loopops *`, each NOPASSWD, and no other command; a row `{name: dev4, user: dev4}` added later adds its two lines on the next converge

#### Scenario: the wrapper runs the delegated verbs and refuses a person's {#deployment/FR-1521/S2}
- **GIVEN** the wrapper's settings for owner `dev1` and repository `lagrange`
- **WHEN** it runs `lagrange priority CHANGE 4`, then `lagrange approve CHANGE`, then `lagrange answer 12 yes --by person`
- **THEN** the first runs `mix lagrange.loop priority CHANGE 4 --by orchestrator` as `dev1` in its checkout with `GATEHOUSE_ACTOR=orchestrator`, and the other two exit 1 naming `approve` and `--by` with actor orchestrator, running nothing

#### Scenario: the key slot is the inventory's {#deployment/FR-1521/S3}
- **GIVEN** `lagrange_loop_operator_keys` with one public key
- **WHEN** the role converges
- **THEN** the operator's `authorized_keys` holds that key with mode 0600, no key pair is generated, and a value holding `PRIVATE KEY` fails the converge

### Requirement: `deployment/FR-1522` - a worktree's build and deps belong to the worktree's owner

Each converge SHALL give every path under `LOOP_ROOT/worktrees/*/*/_build` and `deps` that another account owns to the owner of its worktree directory, for each loop root of the owner's checkouts, from inside the path's own directory and never following a symbolic link. It SHALL name each worktree it changed in a `changed:` line and change nothing, and print nothing, when its owners already hold every path. A relative loop root SHALL be refused, and paths outside `_build` and `deps` SHALL never be changed.

#### Scenario: foreign build paths go back to the owner {#deployment/FR-1522/S1}
- **GIVEN** worktree `lagrange/327036e3` owned by `dev1` whose `_build/test/lib/ecto/ebin` and `deps/phoenix/priv` hold files `dev2` owns, a source file, and a link in `_build` to a directory outside the loop root
- **WHEN** the helper runs over the loop root, and over a loop root whose worktree `dev1` already holds whole
- **THEN** the first run chowns those files and the link itself to `dev1`, and not the source file or the link's target; the second prints nothing and changes nothing

#### Scenario: the role runs it once per loop root and only on an absolute root {#deployment/FR-1522/S2}
- **GIVEN** the owner's checkouts under `~/loops`
- **WHEN** the role converges, or the helper is given `loops/_loop`
- **THEN** the role runs the helper on `~/loops/_loop` expanded to the owner's home and reports a change only on a `changed:` line, and the relative root is refused with exit 2
