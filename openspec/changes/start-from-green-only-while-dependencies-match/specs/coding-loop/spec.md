## MODIFIED Requirements

### Requirement: `coding-loop/FR-261` - a loop on main starts from green

When a loop starts with no base given, or with the base `main` or `origin/main`, and the checkout has `refs/remotes/origin/green` whose `openspec/changes/<change>` is the same as on that base for every change the loop runs and for every change their `depends_on` on the base names, a number naming each change whose id starts with it and `-`, the runner SHALL cut the loop's branches from `origin/green` and SHALL run the preflight of `coding-loop/FR-021` on `origin/green`, so `coding-loop/FR-239` finds it proven and no loop proves main itself. While a loop started from `origin/green`, the merge of a moved base before a turn (`coding-loop/FR-253`) SHALL merge `origin/green`, not the base, so a coder works only on proven commits; the base comes in when the loop lands, which rebases onto it and grades the result. The loop SHALL land on and diff against the base as before. A base given other than `main` or `origin/main`, a checkout without `origin/green`, or a change or a dependency that differs on `origin/green` SHALL leave the base as given.

#### Scenario: a loop on main starts from green {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, and another with the base `main`
- **THEN** each prints that `origin/green` is already proven by green and calls no finish gate in its preflight; given the base as the commit of `main`, or with the change edited on `main` only, the preflight calls the finish gate

#### Scenario: a loop from green brings green, not main {#coding-loop/FR-261/S2}
- **GIVEN** a loop of two tasks started from `origin/green` while `main` is ahead of it
- **WHEN** a commit lands on `main` during the first task, and in a second run `origin/green` also moves to it
- **THEN** the second task's turn sees neither commit of `main` and no base merge is recorded; in the second run it sees both, and the base merge names `origin/green`

#### Scenario: a dependency archived on main since green keeps main {#coding-loop/FR-261/S3}
- **GIVEN** open change 12-ledger with a task on `lib/b/ledger.ex`, change c depending on it with a task on the same file, and `origin/green` at main
- **WHEN** c's loop starts with the dependency named `12-ledger` or `12` and archived on main after green, or open, or the dependency named `99-gone`, which names no change
- **THEN** the archived dependency starts from `main` and holds no task; the open one starts from `origin/green` and holds c's task as held by its dependency 12-ledger, which has not landed; the dangling one starts from `origin/green` and holds nothing
