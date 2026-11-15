## ADDED Requirements

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

When `loop: [staging: [host:]]` names a host from the product's host
inventory, the watch SHALL deploy the base head H to that host when H is
stable: the `prepush` gate passed on H's tree, read from the verdict
record keyed by tree hash (`testing/FR-1034`, written at landing by
`coding-loop/FR-032`), or run in a scratch worktree at H when the record
holds no `prepush` verdict for that tree, its verdict then written to
the same record; no hold on the base and no
revert started and not yet landed (`coding-loop/FR-044`); no landing in
progress; at least one change landed since the commit
`refs/deploy/staging` names, or that ref absent; and no landing within
the last `quiet_minutes` (default 30). The deploy SHALL run `mix
host.deploy --host HOST --json` with `GATEHOUSE_ACTOR=runner` in a clean
scratch worktree checked out at H, then each command of `smoke:`
(default none) in order. When both pass, the runner SHALL move
`refs/deploy/staging` to H and create an annotated tag
`staging-YYYY-MM-DD-N` (N counting that day's staging deploys from 1)
on H whose message holds H, the release's content digest, the changes
landed since the previous staging deploy and each smoke command's exit.
The ref and the tag SHALL be pushed only when `push: true`. With no
`host:` the watch SHALL deploy nothing. `mix lagrange.loop deploy
--staging` and the loop's MCP tool `deploy` SHALL run the same deploy
out of turn, for the person or under `--by orchestrator`
(`coding-loop/FR-009`): it SHALL skip only the quiet window, SHALL
refuse, naming the rule, a head that fails any other condition above,
the hold `staging` included (`coding-loop/FR-046`), and the tag's
message SHALL name who called it.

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
- **GIVEN** a base head a person pushed, with no recorded landing
- **WHEN** the watch reads the base after the quiet window
- **THEN** `prepush` runs in a scratch worktree at that head before any deploy, and a red `prepush` deploys nothing

#### Scenario: staging off {#coding-loop/FR-045/S5}
- **GIVEN** no `staging: [host:]`
- **WHEN** a change lands and the quiet window passes
- **THEN** no deploy runs and no `staging-` tag exists

#### Scenario: a deploy out of turn {#coding-loop/FR-045/S6}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** a chat calls `deploy --staging --by orchestrator`
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, and the tag on H names the orchestrator as the caller

#### Scenario: out of turn under a hold {#coding-loop/FR-045/S7}
- **GIVEN** the setup of S1 and the hold `staging` set
- **WHEN** a chat calls `deploy --staging`
- **THEN** it is refused naming the hold, and no deploy runs

### Requirement: `coding-loop/FR-046` - a failed staging deploy rolls back and holds deploys

When `mix host.deploy` exits 1, the previous release still serves
(`deployment/FR-026`), and the runner SHALL NOT roll back. When it exits
3, or a smoke command fails, the runner SHALL run `mix host.rollback
--host HOST`. In every failure the runner SHALL leave
`refs/deploy/staging` and the tags unchanged, set a hold named
`staging` (`coding-loop/FR-011`) that stops staging deploys and nothing
else, and open one item for the orchestrator (`coding-loop/FR-054`) with
the commit, the failing step, its output's last lines and the
rollback's result; a staging failure SHALL NOT be an escalation item.
`mix lagrange.loop pause --staging` SHALL set the same hold, and
`resume --staging` SHALL lift it, each for the person or under `--by
orchestrator`.

#### Scenario: a failed smoke {#coding-loop/FR-046/S1}
- **GIVEN** a stable base and a smoke command that fails
- **WHEN** the deploy runs
- **THEN** `mix host.rollback --host staging` runs, `refs/deploy/staging` is unchanged, the hold `staging` is set, the orchestrator's inbox holds one item with the command and its output, `on_wait` did not run, and loops keep running

#### Scenario: a failed cutover {#coding-loop/FR-046/S2}
- **WHEN** a scripted `mix host.deploy` exits 1
- **THEN** no rollback runs, the hold `staging` is set, and the next stable base deploys nothing until `resume --staging`

#### Scenario: the orchestrator lifts the hold {#coding-loop/FR-046/S3}
- **GIVEN** the hold `staging` set by a failed smoke, and a later stable base
- **WHEN** a chat calls `resume --staging --by orchestrator`
- **THEN** the hold is gone, `log` names the orchestrator as the one who lifted it, and the next watch deploys the stable base
