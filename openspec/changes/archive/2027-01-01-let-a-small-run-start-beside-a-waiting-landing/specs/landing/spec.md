## MODIFIED Requirements

### Requirement: `coding-loop/FR-256` — one command lands branches and pushes the green tree

`mix lagrange.ship BRANCH... [--log PATH]` SHALL fetch `origin`, refuse a BRANCH that does not resolve before it
ships any, and then ship each BRANCH in the order given: in a throwaway detached tree on the fetched `origin/main`
it SHALL merge the BRANCH alone with the repository's merge drivers, rewrite its generated files as
`coding-loop/FR-2691` says, fetch deps after a merge that changed a `mix.lock`, and run `mix compile`, each step
with `GATEHOUSE_ACTOR=orchestrator`; after compile the guards of `landing/FR-012` SHALL judge the range, and no other
precommit step, affected test or prepush SHALL run before the push. A green head SHALL be
pushed to `main` alone with ssh keepalives, leased on the main it was built on, and checked with `git ls-remote`;
with `--log`, one tab-separated row SHALL then be appended to PATH naming the date, the pushed sha, the BRANCH and a
command that undoes the push. When the lease fails because `main` moved, the BRANCH SHALL be built once more on
the new main. A BRANCH still conflicted after the drivers SHALL be listed, with its paths, for one agent together
with the one command that ships those branches again; a BRANCH that does not merge or compile SHALL be named with its failing step; a BRANCH whose
step ended with no verdict (`landing/FR-014`) SHALL be named with the command that ships it again and never as red;
none of them stops the next BRANCH. After the last BRANCH, when one landed, the whole prepush of the last pushed head SHALL be
queued on the heavy-run queue and SHALL NOT be waited on; its red SHALL produce fix-forward work or the eject of
the culprit by its failing tests (`coding-loop/FR-1586`), never a hold of the next landing. The command SHALL start no agent turn, SHALL leave the
caller's checkout unchanged and SHALL exit non-zero when a BRANCH did not land.

#### Scenario: a red land pushes nothing {#coding-loop/FR-256/S1}
- **WHEN** `mix lagrange.ship lane/red lane/one --log PATH` runs and `mix compile` fails on `lane/red`
- **THEN** `lane/red` is named with `mix compile`, origin's `main` is `lane/one` landed without `lane/red`, and PATH gains one row, for `lane/one`

#### Scenario: a green land is pushed and logged {#coding-loop/FR-256/S2}
- **WHEN** `mix lagrange.ship lane/one lane/two --log PATH` runs and every step passes
- **THEN** `main` moved twice, first to `lane/one`'s head and then to a head whose first parent is it, `mix compile` ran once for each, no affected test, precommit or prepush ran before a push, `green` is unchanged, and PATH gains one row per branch with `push main <sha>` and a command that restores the previous `main`'s content

#### Scenario: main moved after the land {#coding-loop/FR-256/S3}
- **WHEN** origin's `main` gains a commit while a branch compiles
- **THEN** the lease fails, the branch is built once more on the new main and pushed, and origin's `main` holds both

#### Scenario: a conflict after the drivers {#coding-loop/FR-256/S4}
- **WHEN** `lane/clash` conflicts in `one.txt` with `lane/one`, shipped before it, and `lane/two` follows
- **THEN** `lane/one` and `lane/two` land, the output lists `lane/clash: one.txt` for one agent with `mix lagrange.ship lane/clash`, and the caller's checkout is clean

#### Scenario: the full suite runs after, not before {#coding-loop/FR-256/S5}
- **WHEN** two branches landed
- **THEN** one prepush of the last head is queued with `--branch main --sha HEAD --repo ROOT` and its id printed, nothing waits on it, and a run in which nothing landed queues none

#### Scenario: a step with no verdict is no red {#coding-loop/FR-256/S6}
- **WHEN** `mix compile` exits 75 on `lane/one`
- **THEN** the output says `no verdict: lane/one` with `mix lagrange.ship lane/one`, names no red, the command exits non-zero and origin's `main` did not move
