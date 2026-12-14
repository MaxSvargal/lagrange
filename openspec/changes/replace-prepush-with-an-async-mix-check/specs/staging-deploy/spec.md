## MODIFIED Requirements

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

When `loop: [staging: [host:]]` names a host from the product's host
inventory, the watch SHALL deploy the green pointer G, the commit
`refs/remotes/origin/green` of the checkout names, which only the host's
check moves (`deployment/FR-9340`), to that host when G is stable: no hold
on the base and no revert started and not yet landed
(`coding-loop/FR-044`); no landing in progress; at least one change
landed since the commit `refs/deploy/staging` names, or that ref absent;
and no landing within the last `quiet_minutes` (default 30). Without a
green pointer the watch SHALL wait and say so. The watch SHALL never run
a gate on G. The deploy SHALL run `mix host.deploy --host HOST --json`
with `GATEHOUSE_ACTOR=runner` in a clean scratch worktree checked out at
G, then each command of `smoke:` (default none) in order. When both
pass, the runner SHALL move `refs/deploy/staging` to G and create an
annotated tag `staging-YYYY-MM-DD-N` (N counting that day's staging
deploys from 1) on G whose message holds G, the release's content
digest, the changes landed since the previous staging deploy and each
smoke command's exit. The ref and the tag SHALL be pushed only when
`push: true`. With no `host:` the watch SHALL deploy nothing. A deploy
from a verdict row (`coding-loop/FR-361`) SHALL stage the commit a green
check row of the base names, the commit the check moves green to. `mix lagrange.loop deploy --staging` and the loop's MCP
tool `deploy` SHALL run the same deploy out of turn, for the person or
under `--by orchestrator` (`coding-loop/FR-009`): it SHALL skip only the
quiet window, SHALL refuse, naming the rule, a green pointer that fails
any other condition above, the hold `staging` included
(`coding-loop/FR-046`), and the tag's message SHALL name who called it.

#### Scenario: a quiet green base {#coding-loop/FR-045/S1}
- **GIVEN** `staging: [host: :staging, quiet_minutes: 30]`, a green pointer G the check moved 31 minutes after the last landing, one change landed since `refs/deploy/staging`, and no loop landing
- **WHEN** the watch reads the base
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at G, `refs/deploy/staging` names G, and tag `staging-YYYY-MM-DD-1` on G names the digest and the landed change

#### Scenario: a landing inside the quiet window {#coding-loop/FR-045/S2}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** the watch reads the base
- **THEN** no deploy runs, and the watch deploys once 30 minutes have passed since that landing with no new one

#### Scenario: nothing new since the last deploy {#coding-loop/FR-045/S3}
- **GIVEN** `refs/deploy/staging` names the green pointer
- **WHEN** the watch reads the base
- **THEN** no deploy runs

#### Scenario: a head not graded on prepush {#coding-loop/FR-045/S4}
- **GIVEN** a base head a person pushed after the green pointer, and no green pointer in a second checkout
- **WHEN** the watch reads the base after the quiet window
- **THEN** the first checkout deploys the green pointer, not the base head, and no gate runs; the second deploys nothing and waits naming the missing green pointer

#### Scenario: staging off {#coding-loop/FR-045/S5}
- **GIVEN** no `staging: [host:]`
- **WHEN** a change lands and the quiet window passes
- **THEN** no deploy runs and no `staging-` tag exists

#### Scenario: a deploy out of turn {#coding-loop/FR-045/S6}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** a chat calls `deploy --staging --by orchestrator`
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at G, and the tag on G names the orchestrator as the caller

#### Scenario: out of turn under a hold {#coding-loop/FR-045/S7}
- **GIVEN** the setup of S1 and the hold `staging` set
- **WHEN** a chat calls `deploy --staging`
- **THEN** it is refused naming the hold, and no deploy runs

## REMOVED Requirements

### Requirement: `coding-loop/FR-320` - the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing

**Reason**: staging deploys the green pointer the host's check moved (`coding-loop/FR-045`) and runs no gate, so it has no scratch worktree to prepare and no verdict to record.

**Migration**: `deployment/FR-9340` (the check that moves green) and `deployment/FR-2217` (a run cut short is no verdict).
