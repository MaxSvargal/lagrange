## MODIFIED Requirements

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

When `loop: [staging: [host:]]` names a host from the product's host
inventory, the watch SHALL deploy the base head H to that host when H is
stable: the landing gate passed on H's tree, read from the verdict record
keyed by tree hash (`testing/FR-1034`) as a `handback` verdict `ok` or
`pending-heavy` or a `prepush` verdict `ok`, or, when the record holds
neither, a `prepush` run in a scratch worktree at H passed, its verdict then
written to the same record; no hold on the base and no revert started and
not yet landed (`coding-loop/FR-044`); no landing in progress; no staging
deploy running; at least one change landed since the commit
`refs/deploy/staging` names, or that ref absent; and no landing within the
last `quiet_minutes` (default 0). A `prepush` verdict other than `ok` on a
tree that passed the landing gate SHALL NOT stop the deploy. The heads
that land while a deploy runs SHALL be deployed together by the next one,
at the newest stable head. The deploy SHALL run `mix host.deploy --host
HOST --json` with `GATEHOUSE_ACTOR=runner` in a clean scratch worktree
checked out at H, then each command of `smoke:` (default none) in order.
When both pass, the runner SHALL move `refs/deploy/staging` to H and create
an annotated tag `staging-YYYY-MM-DD-N` (N counting that day's staging
deploys from 1) on H whose message holds H, the release's content digest,
the changes landed since the previous staging deploy and each smoke
command's exit. The ref and the tag SHALL be pushed only when `push:
true`. With no `host:` the watch SHALL deploy nothing. `mix lagrange.loop
deploy --staging` and the loop's MCP tool `deploy` SHALL run the same
deploy out of turn, for the person or under `--by orchestrator`
(`coding-loop/FR-009`): it SHALL skip only the quiet window, SHALL refuse,
naming the rule, a head that fails any other condition above, the hold
`staging` included (`coding-loop/FR-046`), and the tag's message SHALL
name who called it.

#### Scenario: a quiet green base {#coding-loop/FR-045/S1}
- **GIVEN** `staging: [host: :staging, quiet_minutes: 30]`, a base head H recorded green on `prepush` 31 minutes ago, one change landed since `refs/deploy/staging`, and no loop landing
- **WHEN** the watch reads the base
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, `refs/deploy/staging` names H, and tag `staging-YYYY-MM-DD-1` on H names the digest and the landed change

#### Scenario: a landing inside the quiet window {#coding-loop/FR-045/S2}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** the watch reads the base
- **THEN** no deploy runs, and the watch deploys once 30 minutes have passed since that landing with no new one

#### Scenario: nothing new since the last deploy {#coding-loop/FR-045/S3}
- **GIVEN** `refs/deploy/staging` names the base head
- **WHEN** the watch reads the base
- **THEN** no deploy runs

#### Scenario: a head not graded on prepush {#coding-loop/FR-045/S4}
- **GIVEN** a base head a person pushed, with no recorded landing: its tree holds no `handback` and no `prepush` verdict
- **WHEN** the watch reads the base
- **THEN** `prepush` runs in a scratch worktree at that head before any deploy, and a red `prepush` deploys nothing

#### Scenario: staging off {#coding-loop/FR-045/S5}
- **GIVEN** no `staging: [host:]`
- **WHEN** a change lands
- **THEN** no deploy runs and no `staging-` tag exists

#### Scenario: a deploy out of turn {#coding-loop/FR-045/S6}
- **GIVEN** the setup of S2
- **WHEN** a chat calls `deploy --staging --by orchestrator`
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, and the tag on H names the orchestrator as the caller

#### Scenario: out of turn under a hold {#coding-loop/FR-045/S7}
- **GIVEN** the setup of S1 and the hold `staging` set
- **WHEN** a chat calls `deploy --staging`
- **THEN** it is refused naming the hold, and no deploy runs

#### Scenario: a landed head deploys at once {#coding-loop/FR-045/S10}
- **GIVEN** `staging: [host: :staging]` with no `quiet_minutes`, a base head H whose tree holds a `handback` verdict `ok` and no `prepush` verdict, landed one minute ago, one change landed since `refs/deploy/staging`, and no loop landing
- **WHEN** the watch reads the base
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, `refs/deploy/staging` names H, and tag `staging-YYYY-MM-DD-1` on H names the digest and the landed change

#### Scenario: a red prepush does not hold a landed head {#coding-loop/FR-045/S8}
- **GIVEN** the setup of S10, with a `prepush` verdict `failed` recorded on H's tree
- **WHEN** the watch reads the base
- **THEN** H deploys as in S1

#### Scenario: landings during a deploy go out together {#coding-loop/FR-045/S9}
- **GIVEN** a staging deploy of H1 running, and H2 then H3 landing before it ends, each with a `handback` verdict `ok`
- **WHEN** the deploy of H1 ends and the watch reads the base
- **THEN** the next deploy runs once, at H3, and its tag names both changes; no deploy of H2 runs

## ADDED Requirements

### Requirement: `coding-loop/FR-2059` - prepush grades the base in the background and a red opens a fix item

With `loop: [staging: [host:]]` set, the watch SHALL start a `prepush` of each base head whose tree has no `prepush` verdict, apart from its tick and one at a time, grading the newest head when one finishes and skipping the heads that landed between, whether or not a staging deploy waits on it. A red `prepush` on a head of the base SHALL open one inbox item for the orchestrator, keyed by that head, naming the head, the failed steps and their first findings, and a later head whose `prepush` passes SHALL close every such item. A red `prepush` SHALL set no hold and SHALL NOT stop a staging deploy (`coding-loop/FR-045`); a production deploy keeps requiring a green `prepush` on the tree it deploys.

#### Scenario: a red prepush opens one item and staging goes on {#coding-loop/FR-2059/S1}
- **GIVEN** a landed head H with a `handback` verdict `ok`, staged, and a background `prepush` of H that ends red in step `test`
- **WHEN** the watch reads the base
- **THEN** one item for the orchestrator names H and `test` with its first finding, no hold is set, and the next landed head deploys to staging

#### Scenario: a green head closes the item {#coding-loop/FR-2059/S2}
- **GIVEN** the open item of S1 and a later head H2 whose background `prepush` passes
- **WHEN** the watch reads the base
- **THEN** the item is closed and no new one is opened

#### Scenario: one grade at a time, on the newest head {#coding-loop/FR-2059/S3}
- **GIVEN** a background `prepush` of H1 running, and H2 then H3 landing before it ends
- **WHEN** it ends and the watch reads the base
- **THEN** the next `prepush` grades H3, and none runs for H2

### Requirement: `coding-loop/FR-2060` - a landing outside the loop deploys staging

When a landing by the orchestrator moves the base (`mix gatehouse.land run`, or `mix lagrange.land --batch NAME --push`), the lander SHALL then run the out-of-turn staging deploy of `coding-loop/FR-045` for the new head, `mix lagrange.loop deploy --staging --by orchestrator` in the base checkout, when the repository sets `loop: [staging: [host:]]`, and SHALL print its result: the tag, the refusal naming its rule, or the failure. A refused or failed staging deploy SHALL NOT undo the landing, fail the lander or stop the next entry.

#### Scenario: a lane's landing is staged {#coding-loop/FR-2060/S1}
- **GIVEN** a repository with `staging: [host: :staging]` and one lane queued with a passing hand-back gate
- **WHEN** `mix gatehouse.land run` lands it
- **THEN** after the merge a scripted command runner receives `mix lagrange.loop deploy --staging --by orchestrator` in the base checkout, and the lander prints the tag it reported

#### Scenario: a staging failure leaves the landing {#coding-loop/FR-2060/S2}
- **GIVEN** the setup of S1 and a scripted staging deploy that exits 1 naming the failed step
- **WHEN** `mix gatehouse.land run` lands the lane
- **THEN** the base holds the merge, the lander prints the failed step, and the lander exits as for a landing that passed

#### Scenario: staging off, no deploy {#coding-loop/FR-2060/S3}
- **GIVEN** a repository with no `loop: [staging: [host:]]`
- **WHEN** `mix gatehouse.land run` lands a lane
- **THEN** the command runner receives no staging deploy

### Requirement: `coding-loop/FR-2061` - staging may name an instance of the product

When `loop: [staging: [host:, instance: NAME]]` is set, the staging deploy SHALL run `mix host.deploy --host HOST --instance NAME --json` and a rollback of `coding-loop/FR-046` SHALL run `mix host.rollback --host HOST --instance NAME`; a deploy refused by `deployment/FR-2042` SHALL fail as a failed cutover does, setting the hold `staging`. `Lagrange.Loop.Config` SHALL raise naming `instance:` for a value that is not a lowercase row name, or one set together with `deploy:` or `release:`.

#### Scenario: the loop deploys to the staging instance {#coding-loop/FR-2061/S1}
- **GIVEN** `staging: [host: :prod, instance: "axonnstage"]` and a stable base head H
- **WHEN** the watch deploys H and a smoke command then fails
- **THEN** the deploy runs `mix host.deploy --host prod --instance axonnstage --json` and the rollback runs `mix host.rollback --host prod --instance axonnstage`

#### Scenario: an instance with a product command is refused {#coding-loop/FR-2061/S2}
- **GIVEN** `staging: [host: :prod, instance: "axonn-stage"]`, or `instance:` set beside `deploy:`
- **WHEN** the loop config is validated
- **THEN** it raises naming `instance:`

### Requirement: `coding-loop/FR-2062` - a landing waits for no prepush

A landing SHALL merge and move the base once the hand-back gate passed on the tree it lands: the land queue's finish gate (`mix gatehouse.land run`, and the loop's own landing through it) SHALL be the hand-back alone, and `mix lagrange.land --batch NAME --push` SHALL push `main` once the hand-back gate passed on the batch's merged tree. `prepush` SHALL then grade the landed base in the background (`coding-loop/FR-2059`), and `mix lagrange.land` SHALL move `green` only to a head whose `prepush` passed: at the start of each run with `--push`, to the newest commit of `main` whose tree holds a `prepush` verdict `ok`.

#### Scenario: the lander merges on a passing hand-back {#coding-loop/FR-2062/S1}
- **GIVEN** a queued lane whose hand-back gate passes and a step runner that would fail `prepush`
- **WHEN** `mix gatehouse.land run` runs
- **THEN** the lane is merged onto the base, the runner was never asked for `prepush`, and the land log records the merge

#### Scenario: a batch pushes main and leaves green {#coding-loop/FR-2062/S2}
- **GIVEN** a batch whose merged tree passes the hand-back gate and whose `prepush` has not run
- **WHEN** `mix lagrange.land BRANCH --batch NAME --push` runs
- **THEN** `main` moves to the batch head, `green` stays where it was, and a `prepush` of the head is queued without being waited on

#### Scenario: green follows the newest passing head {#coding-loop/FR-2062/S3}
- **GIVEN** `main` at M2 over M1, a `prepush` verdict `ok` on M1's tree and none on M2's
- **WHEN** the next `mix lagrange.land --push` runs
- **THEN** `green` moves to M1 before its batch lands, and not to M2
