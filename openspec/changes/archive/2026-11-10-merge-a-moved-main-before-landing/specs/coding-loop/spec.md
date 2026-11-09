## ADDED Requirements

### Requirement: `coding-loop/FR-251` — landing merges a moved main before and after the gates

`mix lagrange.land` SHALL fetch `origin` and merge `origin/main` into
the landing tree after the branches and before the first gate. When
`origin/main` has moved once the gates pass, it SHALL merge it again and
rerun both gates on the new tree, for at most two gate rounds, and then
stop with the merge of `origin/main` as the fix. A merge of `origin/main`
that conflicts SHALL be aborted and SHALL stop the command with the
conflicting paths and the fix before any gate runs. It SHALL print the
push command only when `origin/main` is an ancestor of the tree after
the last round, and push nothing.

#### Scenario: main moved before the gates {#coding-loop/FR-251/S1}
- **WHEN** `origin`'s `main` gains a commit before `mix lagrange.land` runs
- **THEN** the land tree holds that commit, each gate ran once, and the push command is printed

#### Scenario: main moved during the gates {#coding-loop/FR-251/S2}
- **WHEN** `origin`'s `main` gains a commit while the gates run and it merges cleanly
- **THEN** the tree holds that commit, both gates ran a second time there, and the push command is printed

#### Scenario: main keeps moving {#coding-loop/FR-251/S3}
- **WHEN** `origin`'s `main` gains a commit during each of two gate rounds
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: main conflicts with the tree {#coding-loop/FR-251/S4}
- **WHEN** `origin/main` conflicts with the tree
- **THEN** the merge is aborted, the command fails naming the conflicting paths, and no gate runs
