## ADDED Requirements

### Requirement: `coding-loop/FR-620` - one steward run passes every repository its policy names

`mix lagrange.loop steward` SHALL run the steward's pass of
`coding-loop/FR-365` once for each repository its policy names, in the order
the policy first names them, and each pass SHALL judge only that
repository's stream rows. Each pass SHALL run in the steward's checkout of
its repository: the checkout the command runs from when it is a checkout of
that repository, else the directory named for the repository beside it, or
under `--checkouts DIR` when given. An act pass SHALL fetch its checkout from
the checkout's `origin` before it judges a row, and a staging deploy SHALL
take that remote's main as the base. A repository whose checkout is missing
or belongs to another repository SHALL get one escalation in its own digest
naming the path and what was found there, and no action. The passes of one
run SHALL share one state file and one set of daily caps.

#### Scenario: each repository in its own checkout {#coding-loop/FR-620/S1}
- **GIVEN** a steward checkout of `alpha` and a checkout of `beta` beside it, a policy that lands `alpha` batches and deploys `beta` main, a green `prepush` row of an `alpha` batch and one of `beta` main, and recording actions
- **WHEN** `mix lagrange.loop steward` runs once from `alpha`'s checkout
- **THEN** the land is called once with `alpha`'s row and `alpha`'s checkout as root, the deploy once with `beta`'s row and `beta`'s checkout as root, and no verb receives a row of the other repository

#### Scenario: the repository's own command deploys {#coding-loop/FR-620/S2}
- **GIVEN** `beta`'s `.gatehouse.exs` with `loop: [staging: [deploy: ["sh", "deploy.sh"]]]`, a stub `deploy.sh` that writes its working directory, `HEAD` and `GATEHOUSE_ACTOR` to a file, and a green host `prepush` row of `beta` main at C
- **WHEN** a run passes `beta` with the host's actions
- **THEN** the stub ran once in a clean worktree of `beta`'s checkout at C with `GATEHOUSE_ACTOR=runner`, `beta`'s `refs/deploy/staging` names C, a `serve` row names C, and `alpha`'s checkout has no `refs/deploy/staging`

#### Scenario: a commit only the mirror holds {#coding-loop/FR-620/S3}
- **GIVEN** `beta`'s checkout cloned from a bare mirror, a commit C pushed to the mirror's main after the clone, and a green `prepush` row of `beta` at C
- **WHEN** a run passes `beta`
- **THEN** it fetches C from the mirror and deploys C once, where without the fetch it would wait with "C is not on main"

#### Scenario: a repository with no checkout {#coding-loop/FR-620/S4}
- **GIVEN** the setup of S1 and a policy entry for `gamma`, with no directory `gamma` beside `alpha`'s checkout, and then a directory `gamma` that is a clone of `beta`
- **WHEN** a run runs in each case
- **THEN** no verb runs for `gamma`, `gamma`'s digest lists one escalation naming the path and, in the second case, the repository `beta` found there, and `alpha`'s and `beta`'s verbs run as in S1

#### Scenario: the caps hold across repositories {#coding-loop/FR-620/S5}
- **GIVEN** a daily cap of 1 turn, an `alpha` entry that answers an ask by a model pick that spends 1 turn, a `beta` entry that answers an ask the same way, and an ask row of each
- **WHEN** one run runs
- **THEN** `alpha`'s ask is answered, `beta`'s is not, and `beta`'s digest says the steward stopped at its cap until 00:00 UTC

### Requirement: `coding-loop/FR-621` - holds and digests stay per repository in a run

In a run of `coding-loop/FR-620`, the hold `steward` of the repository the
command runs from SHALL stop every pass of the run, as `pause --steward` does
by `coding-loop/FR-367` and `coding-loop/FR-517`, and a hold of no repository
SHALL do the same. The hold `steward` of any other repository SHALL stop
only that repository's pass, and the run's output SHALL name it with who
placed it. The staging hold, the rollback, `refs/deploy/staging` and the
staging tag of `coding-loop/FR-046` SHALL be read and written in the
checkout of the repository whose row was staged, and each escalation SHALL
go to the digest of the repository whose row raised it (`coding-loop/FR-516`).

#### Scenario: another repository's hold stops only it {#coding-loop/FR-621/S1}
- **GIVEN** the setup of `coding-loop/FR-620/S1`, and `pause --steward` run in a second checkout of `beta`
- **WHEN** a run runs
- **THEN** `alpha`'s land runs, no verb runs for `beta`, and the output names `beta`'s hold and who placed it

#### Scenario: the home repository's hold stops the run {#coding-loop/FR-621/S2}
- **GIVEN** the setup of `coding-loop/FR-620/S1`, and `pause --steward` run in a second checkout of `alpha`
- **WHEN** a run runs
- **THEN** no verb runs for `alpha` or `beta`, the output names `alpha`'s hold, and after `resume --steward` the next run takes both actions

#### Scenario: a failed deploy holds its own repository's staging {#coding-loop/FR-621/S3}
- **GIVEN** `alpha` and `beta` each with a stub staging deploy, `beta`'s exiting 1, and a green host `prepush` row of each main
- **WHEN** a run runs, then a green row of `beta` main at a later commit arrives and a second run runs
- **THEN** `alpha`'s deploy ran and its `refs/deploy/staging` moved, `beta`'s staging hold is set in `beta`'s checkout with its ref unchanged and one item naming the commit, and the second run deploys nothing for `beta`

#### Scenario: an escalation goes to its repository's digest {#coding-loop/FR-621/S4}
- **GIVEN** a policy that deploys `beta` main, and a `beta` row the entry matches that is not a green `prepush` row of a commit
- **WHEN** a run runs from `alpha`'s checkout
- **THEN** `mix lagrange.loop inbox` run in a second checkout of `beta` lists the steward's digest entry for that row once, and the inbox of `alpha` lists no steward entry

### Requirement: `coding-loop/FR-622` - a person holds one repository from the steward's host

`mix lagrange.loop pause --steward --repo NAME` and `resume --steward --repo
NAME` SHALL place and lift the hold `steward` of repository NAME from any
checkout whose loop database is the steward's. `pause --staging --repo NAME`,
`resume --staging --repo NAME` and `log --staging --repo NAME` SHALL act on
the staging of the steward's checkout of NAME, found in the directory the
host profile's `steward: [checkouts: DIR]` names. When the profile names no
`checkouts:`, or DIR holds no checkout of NAME, the staging forms SHALL exit
non-zero naming what is missing and change nothing. Each form SHALL keep
`--by orchestrator` as its form without `--repo` does.

#### Scenario: hold and lift another repository's pass {#coding-loop/FR-622/S1}
- **GIVEN** the setup of `coding-loop/FR-620/S1`
- **WHEN** `pause --steward --repo beta` runs in `alpha`'s checkout, a run runs, then `resume --steward --repo beta` runs and a second run runs
- **THEN** the first run lands `alpha`'s batch and takes no action for `beta`, and the second run deploys `beta`

#### Scenario: lift a repository's staging hold {#coding-loop/FR-622/S2}
- **GIVEN** `beta`'s staging hold set by a failed deploy as in `coding-loop/FR-621/S3`, a host profile with `steward: [checkouts: DIR]` naming the directory of `beta`'s checkout, and a later green row of `beta` main
- **WHEN** `resume --staging --repo beta --by orchestrator` runs in a checkout of another repository, then a run runs
- **THEN** the hold is lifted, `log --staging --repo beta` names the orchestrator as the one who lifted it, and the run deploys `beta`

#### Scenario: no checkouts named {#coding-loop/FR-622/S3}
- **GIVEN** `beta`'s staging hold set, and a host profile with no `steward: [checkouts:]`
- **WHEN** `resume --staging --repo beta` runs
- **THEN** it exits non-zero naming `steward: [checkouts:]`, and the hold stays

### Requirement: `coding-loop/FR-623` - the shadow pass covers every repository

`mix lagrange.loop steward --dry-run` SHALL run the shadow pass of
`coding-loop/FR-497` for each repository a run of `coding-loop/FR-620` would
pass, each record naming its repository, and SHALL fetch nothing: it judges
each checkout as it finds it and its record names the commit of the main it
read. The model usage of one repository's shadow SHALL count against the
caps for the shadows after it in the same run.

#### Scenario: a shadow run over two repositories {#coding-loop/FR-623/S1}
- **GIVEN** the setup of `coding-loop/FR-620/S1`, with `beta`'s checkout one commit behind its mirror
- **WHEN** `mix lagrange.loop steward --dry-run` runs from `alpha`'s checkout
- **THEN** its output holds one shadow record that would land `alpha`'s batch and one that would deploy `beta`'s row, each naming its repository and the main commit it read, no verb ran, and the refs of both checkouts, the state file and the verdict stream are byte for byte what they were

#### Scenario: a held repository in a shadow run {#coding-loop/FR-623/S2}
- **GIVEN** the setup of S1 and the hold `steward` of `beta`
- **WHEN** a shadow run runs
- **THEN** `beta`'s first record names its hold and who placed it, `beta`'s deploy record follows, and the hold is still in place

### Requirement: `coding-loop/FR-624` - the host gives the steward a checkout of each staged repository

With the steward enabled, the converge of the `loop_host` role SHALL give
the steward a checkout of each loop row that sets `staging`, beside its own
checkout and named for the row, cloned from that row's mirror as the steward
and kept on the steward's branch by a fast-forward as its own checkout is.
It SHALL fetch and compile dependencies only in the steward's own checkout.
It SHALL write the directory that holds the checkouts into the host
profile's `steward:` entry as `checkouts:`. A row whose mirror lacks the
branch SHALL leave no checkout and a warning naming the checkout, the mirror
and the branch, and SHALL NOT fail the converge.

#### Scenario: a checkout per staging row {#coding-loop/FR-624/S1}
- **GIVEN** the steward enabled, loop rows `product-staging` with `staging: true` and `product` with `staging: false`, and a mirror of each and of the steward's own repository
- **WHEN** the role converges, and converges again after `product-staging`'s mirror moved
- **THEN** the steward's home holds a checkout `product-staging` on its mirror's main and none for `product`, the second converge fast-forwards it, `mix` ran only in the steward's own checkout, and the owner's host profile names the home in `steward: [checkouts:]`

#### Scenario: a staging row whose mirror lacks the branch {#coding-loop/FR-624/S2}
- **GIVEN** the setup of S1, with `product-staging`'s mirror lacking the branch
- **WHEN** the role converges
- **THEN** the converge succeeds, no `product-staging` checkout exists, and a warning names the checkout, the mirror and the branch
