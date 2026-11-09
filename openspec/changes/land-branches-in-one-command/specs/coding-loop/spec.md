## ADDED Requirements

### Requirement: `coding-loop/FR-249` — one command lands branches up to the push

`mix lagrange.land BRANCH... [--name NAME]` SHALL fetch `origin`, refuse
before creating anything a BRANCH that does not resolve, and make the
worktree `land/NAME` from `origin/main` at `<repo>-wt/land-NAME` through
the lane worktree command of `testing/FR-1109`, so it starts from the
invoking checkout's build. NAME defaults to the first BRANCH's last path
segment. In that tree it SHALL run `git merge --no-edit` for each BRANCH
in order, then `mix precommit`, then `mix openspec.check`, each with
`GATEHOUSE_ACTOR=orchestrator`, then fetch `origin` and check that
`origin/main` is an ancestor of the tree's head. When every step passes it
SHALL print the push command for that tree and push nothing. The first
failing step SHALL stop it with the step, the tree and the fix. Run again
with the same NAME, it SHALL reuse the tree on `land/NAME`, so a fix made
there continues the landing.

#### Scenario: a green landing prints the push {#coding-loop/FR-249/S1}
- **WHEN** `mix lagrange.land lane/one lane/two` runs and every step passes
- **THEN** `land/one` holds both branches, `mix precommit` and `mix openspec.check` ran there in that order as the orchestrator, the output names `git -C <tree> push origin HEAD:main`, and `origin`'s `main` is unchanged

#### Scenario: a red gate stops the landing {#coding-loop/FR-249/S2}
- **WHEN** `mix precommit` fails in the tree
- **THEN** the command fails naming `mix precommit`, the tree and the fix, `mix openspec.check` does not run, and the same command run again after the fix reuses the tree and passes

#### Scenario: origin/main moved during the gates {#coding-loop/FR-249/S3}
- **WHEN** `origin`'s `main` gains a commit the tree lacks while the gates run
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: an unknown branch or a conflict {#coding-loop/FR-249/S4}
- **WHEN** a BRANCH does not resolve, or a BRANCH conflicts with the ones merged before it
- **THEN** an unknown BRANCH fails before any tree is created, and a conflict fails naming the branch and the commit that concludes the merge, before any gate runs
