## ADDED Requirements

### Requirement: `coding-loop/FR-595` - a local base ahead of the mirror is one item for the orchestrator

When the repository's `.gatehouse.exs` has a `handback:` section and the
checkout has the remote its `remote:` names (default `server`), each
watch tick SHALL fetch that remote's base branch and, when the local base
branch holds commits the remote's branch lacks, SHALL record one
`base_ahead` event per local head and keep one open inbox item for the
orchestrator keyed `ahead:<branch>`, opened through `on_wait` once and
updated in place, naming the count of those commits, both commits, the
subjects of up to five of them and the step "run the gates on the branch
and carry it into the next train by merge". The tick SHALL close the item
when the remote's branch contains the local head. `mix lagrange.loop
status` SHALL print the item's reason on one line while it is open. The
check SHALL NOT write any local branch, the index or the work tree. A
failed fetch SHALL leave the item as it is, with the failure in its
reason.

#### Scenario: owner commits open one item {#coding-loop/FR-595/S1}
- **GIVEN** a checkout whose `handback:` names remote `server`, and a local `main` holding two commits `server/main` lacks
- **WHEN** the watch ticks twice
- **THEN** one open item keyed `ahead:main` names `2`, both commits and the two subjects, `on_wait` ran once, one `base_ahead` event exists, `main` keeps its commit, and `status` prints a line holding `Ahead:`

#### Scenario: the item closes when the mirror holds the head {#coding-loop/FR-595/S2}
- **GIVEN** the open item of `coding-loop/FR-595/S1`
- **WHEN** the local `main` is pushed to `server` and the watch ticks
- **THEN** the item is closed and `status` prints no `Ahead:` line

#### Scenario: no mirror remote, no item {#coding-loop/FR-595/S3}
- **GIVEN** a checkout with no `handback:` section, and a local `main` ahead of its upstream
- **WHEN** the watch ticks
- **THEN** no `ahead:` item and no `base_ahead` event exist

### Requirement: `coding-loop/FR-596` - the landing follows origin only by fast-forward

`Lagrange.Loop.Land.follow/3` SHALL move the local base to `origin`'s
commit only when the local base's commit is an ancestor of it. When the
local base holds commits `origin` lacks, it SHALL leave the branch where
it is and return `:ok`.

#### Scenario: a base ahead of origin keeps its commits {#coding-loop/FR-596/S1}
- **GIVEN** `push: true`, no checkout on `main`, and a local `main` holding one commit `origin/main` lacks
- **WHEN** the watch ticks
- **THEN** `refs/heads/main` keeps that commit
