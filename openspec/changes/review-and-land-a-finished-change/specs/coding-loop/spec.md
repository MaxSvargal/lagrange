## ADDED Requirements

### Requirement: `coding-loop/FR-019` — a reviewing agent judges the whole change before it is finished

When every task of a change has converged and the radius's `finish:`
commands have passed (`coding-loop/FR-020`), the loop SHALL start a
reviewer: a fresh
agent session, not a coder's, on the model `loop: [models: [reviewer:]]`
pins for the change's radius (`coding-loop/FR-022`, by default the
`fallback:` model), whose tools are only Read, Grep and Glob, and whose prompt holds
the change's proposal and tasks, the specifications and contract it
has, the per-diff report of `verification/FR-906` and the diff against
the base, and not the coder's sessions. The reviewer SHALL skip style
and answer with a final JSON verdict the loop validates against its
schema: `pass`, `block` or `unknown`, with findings shaped as the gate's
(file, line, message, fix). A verdict SHALL never pass a change whose
check is red. Blocking findings SHALL go to a repair run with a fresh
coder session (`coding-loop/FR-033`) that holds them, graded by the gate
as any task, and the reviewer SHALL judge again in a fresh session. Past
`review_rounds` (default 2) the change SHALL park with an ask naming the
open findings. An `unknown` verdict SHALL get one more fresh reviewer
session, and a second `unknown` SHALL park with an ask. The loop SHALL
refuse to start when the product's settings name the same model for
`coder:` and `reviewer:` at any radius (`coding-loop/FR-022`). The
reviewer's model and effort SHALL be pinned as the coder's are. Over the last 20 reviewed
changes, `status` SHALL show the reviewer's blocking findings and the
share of them whose named file the repair run that held them changed,
and SHALL name the removal rule "reviewer rarely acted on" when that
share is under 10%.

#### Scenario: findings go back {#coding-loop/FR-019/S1}
- **GIVEN** a change whose tasks converged
- **WHEN** the reviewer returns one blocking finding
- **THEN** a repair run's coder receives that finding's file, line, message and fix, and after it converges a new reviewer session judges again

#### Scenario: the reviewer cannot write {#coding-loop/FR-019/S2}
- **WHEN** the scripted reviewer tries to edit a file in the worktree
- **THEN** the tool call is denied, the worktree is unchanged, and the denial is a run event

#### Scenario: one model for both {#coding-loop/FR-019/S3}
- **GIVEN** settings naming the same model for `coder:` and `reviewer:` at `contained`, and no `reviewer:` entry for the other radii
- **WHEN** the loop starts any change
- **THEN** it refuses naming both settings, and no coder turn ran

#### Scenario: the reviewer cannot decide {#coding-loop/FR-019/S4}
- **WHEN** the reviewer answers `unknown` twice in a row
- **THEN** the second answer ran in a new session, the change waits on a person with an ask naming the verdicts, and nothing is archived

#### Scenario: the reviewer's yield {#coding-loop/FR-019/S5}
- **GIVEN** 20 reviewed changes whose blocking findings number 30, of which 2 had their named file changed by the repair run that held them
- **WHEN** a person runs `status`
- **THEN** it shows the reviewer's blocking findings and the share acted on, and names the removal rule "reviewer rarely acted on"

### Requirement: `coding-loop/FR-020` — the runner archives and merges a finished change

When every task of a change has converged, the loop SHALL run the
commands `loop: [finish:]` names for the change's radius, before the
reviewer (`coding-loop/FR-019`). When they pass and the reviewer's
verdict is `pass`, the loop SHALL archive the change with
`openspec archive` and `mix gatehouse.openspec.lock --write` in one commit
on the run's branch made with `GATEHOUSE_ACTOR=runner`, and land the
branch on the base (`coding-loop/FR-032`).
A rebase conflict, a failing gate after the rebase, or an archive that
`openspec archive` refuses SHALL go to a repair run with a fresh coder
session that holds the conflicting hunks or the findings, graded as any
task. Past `finish_repairs` (default 1) the change SHALL park with an ask
naming the files or findings, and leave the base unchanged. The loop
SHALL push only when the product's settings set `push: true`.

#### Scenario: a finished change {#coding-loop/FR-020/S1}
- **GIVEN** a change whose reviewer passed and whose base has not moved
- **WHEN** the finish runs
- **THEN** the base holds the change's commits and an archive commit, the change is under `openspec/changes/archive/`, the lock is rewritten, and nothing was pushed

#### Scenario: the base moved and conflicts {#coding-loop/FR-020/S2}
- **GIVEN** a commit on the base touching the same lines as the change
- **WHEN** the finish rebases
- **THEN** a repair run's coder receives the conflicting hunks, and when its resolution passes the gate the base gains the change's merge commit; when it does not, the change parks with an ask naming the files and the base is unchanged

#### Scenario: a finish command fails {#coding-loop/FR-020/S3}
- **GIVEN** a `critical` change and a `finish: [critical:]` command that fails
- **WHEN** the finish runs
- **THEN** the failure goes to a repair run as the reviewer's findings do, no reviewer session ran, and nothing is archived

### Requirement: `coding-loop/FR-032` — a branch lands on the base one at a time

Landing a branch on the base SHALL rebase the branch on the base head
OLD, run the finish gate (`coding-loop/FR-021`) on it, make one merge
commit M with parents OLD and the graded head NEW (`git merge --no-ff`,
so M's tree is NEW's tree), whose subject names the change, and move the
base from OLD to M in one compare-and-swap: `git update-ref
refs/heads/BASE M OLD`, or, when a checkout has the base checked out,
`git -C CHECKOUT merge --ff-only M`, so that checkout's files follow.
When the swap fails because the base moved, the branch SHALL be rebased
on the new head and graded again before another swap. The loop SHALL
write the finish gate's verdict on each landed M to the one verdict
record `hand-back-a-lane-after-a-trial-merge` keeps (`testing/FR-1034`),
keyed by the tree hash the gate passed on, and SHALL keep no verdict
record of its own; the run event names M and that tree hash. A rebase conflict, a failing gate, or a person's uncommitted
change in the base's checkout that blocks the fast-forward SHALL leave
the base unchanged and hand the conflicting hunks, the findings or the
files back to the caller.

#### Scenario: two landings at once {#coding-loop/FR-032/S1}
- **GIVEN** two changes whose reviewers pass in the same minute
- **WHEN** both finishes land
- **THEN** the second's swap fails or waits on the first's, it rebases on the base the first moved, and its gate runs after that rebase

#### Scenario: a red gate after the rebase {#coding-loop/FR-032/S2}
- **WHEN** the finish gate fails on a rebased branch
- **THEN** the base is unchanged, no head is recorded, and the caller holds the findings

#### Scenario: the base checked out {#coding-loop/FR-032/S3}
- **GIVEN** a person's checkout with the base checked out and a clean tree
- **WHEN** a finish lands
- **THEN** that checkout's HEAD is the landed head and `git status` in it is clean

#### Scenario: one merge commit per change {#coding-loop/FR-032/S4}
- **GIVEN** a change whose branch holds four task commits and an archive commit
- **WHEN** the finish lands
- **THEN** the base's first-parent history gains exactly one commit, a merge whose subject names the change and whose tree equals the graded head's tree

### Requirement: `coding-loop/FR-026` — the runner owns the worktrees and branches it made

After the finish lands the branch on the base, the loop SHALL remove the run's
worktree and delete its branch. A parked run SHALL keep both, so `--from`
continues it. `mix lagrange.loop gc` SHALL remove worktrees and branches
of runs that ended and are merged or abandoned, and of `loop/` branches
already reachable from the base, and SHALL never touch a parked run, a
live run, or a branch the loop did not make. `--dry-run` SHALL print what
it would remove. A run whose runner died SHALL be reported by `gc` as
interrupted and left in place.

#### Scenario: after the merge {#coding-loop/FR-026/S1}
- **WHEN** a change's finish lands on the base
- **THEN** `git worktree list` no longer shows the run's worktree and its `loop/` branch is gone

#### Scenario: gc leaves a parked run {#coding-loop/FR-026/S2}
- **GIVEN** one merged run, one parked run and a person's branch `fix-x`
- **WHEN** a person runs `gc`
- **THEN** only the merged run's worktree and branch are removed

#### Scenario: a runner that died {#coding-loop/FR-026/S3}
- **GIVEN** a run whose state is running and whose runner process is gone
- **WHEN** a person runs `gc --dry-run`
- **THEN** it names the run as interrupted and removes nothing

### Requirement: `coding-loop/FR-035` — the reviewer decides a change request

Before a change request's ask reaches a person (`coding-loop/FR-005`),
the loop SHALL run deterministic checks on the change with the
request's proposed replacement in place of its current text: the current
text is found once in the file the request names, `openspec validate
--strict` passes, `mix gatehouse.openspec.ids` finds no collision, and
no scenario id is removed without a replacement in the same
requirement. A failed check SHALL reject the request with its findings.
Then a reviewer (`coding-loop/FR-019`), on the model of the two that did
not write the request, SHALL hold the request, its evidence, the change
and the base's specifications, and answer `accept`, `reject`, `revise`
or `unknown` with reasons, and SHALL mark a request that touches tenant
isolation, money, security or lost data, or that contradicts another
specification. On `accept` the runner SHALL apply the
replacement in one commit on the run's branch made with
`GATEHOUSE_ACTOR=runner`, whose body names the request and its evidence
and whose trailer `Reviewed-by:` names the reviewer's session and model,
and resume the waiting coder session with that commit. On `reject` or
`revise` the reasons SHALL go back to a fresh coder session for the task,
which works to the specification as written or files a revised request.
A change with an accepted request SHALL run `mix gatehouse.mutate` on
its diff in the finish whatever its radius, and a mutant surviving on a
line it changed SHALL be a finding for a repair. The ask SHALL go to
the person (`coding-loop/FR-054`), with the reason, when: the request
names a file outside the change, a requirement already archived under
`openspec/specs/`, the principles or the product's `openspec:` settings;
the change's `blast_radius` is `critical`; or the reviewer marks it. The
ask SHALL go to the orchestrator first, with the reason, when the second
non-accepting verdict on the task's requests lands, a second `unknown`
lands, or a breaker holds (`coding-loop/FR-036`). In the first case no
reviewer session SHALL run before the ask.

#### Scenario: an accepted request {#coding-loop/FR-035/S1}
- **GIVEN** a contained change whose coder filed a request whose checks pass
- **WHEN** the reviewer answers `accept`
- **THEN** the branch has one runner commit applying the replacement with a `Reviewed-by:` trailer, and the waiting coder session resumes with it

#### Scenario: a check decides first {#coding-loop/FR-035/S2}
- **GIVEN** a request whose replacement removes a scenario id with no replacement
- **WHEN** the loop handles the request
- **THEN** it is rejected naming the scenario id, and no reviewer session ran

#### Scenario: rejected twice {#coding-loop/FR-035/S3}
- **GIVEN** a `contained` change
- **WHEN** the reviewer rejects a task's request and then its revised request
- **THEN** the task waits with an ask naming both verdicts, addressed to the orchestrator, and `on_wait` did not run

#### Scenario: an exception {#coding-loop/FR-035/S4}
- **GIVEN** a `critical` change whose coder filed a request
- **WHEN** the loop handles the request
- **THEN** no reviewer session ran, and the ask is addressed to the person, names the radius as the reason, and reached `on_wait`

#### Scenario: the reviewer is the other model {#coding-loop/FR-035/S5}
- **GIVEN** a request filed by the restart's session on the fallback model
- **WHEN** the reviewer decides it
- **THEN** the reviewer's session ran on the coder's model

### Requirement: `coding-loop/FR-036` — breakers take change requests from the reviewer

The loop SHALL hold the reviewer's decisions on change requests when
more than `loop: [scr_daily:]` (default 5) requests were accepted in the
repository that day, or when a person reverted 2 of the last 10 accepted
ones, until a person runs `mix lagrange.loop resume --scr`. While the
breaker holds, each request's ask SHALL go to the orchestrator first,
and to the person when it is an escalation item (`coding-loop/FR-035`,
`coding-loop/FR-054`); the held breaker itself SHALL be an item for the
person, and `resume --scr` SHALL refuse `--by orchestrator`. `mix lagrange.loop scr list` SHALL list
each request with its state (open, accepted, rejected, escalated or
reverted), its verdict and its evidence. `mix lagrange.loop scr revert ID
--note TEXT` SHALL revert an accepted request's commit in one commit
holding the note, SHALL refuse an agent actor, and SHALL count toward the
breaker. `status` SHALL show the counts of accepted, rejected, escalated
and reverted requests.

#### Scenario: the daily breaker {#coding-loop/FR-036/S1}
- **GIVEN** `scr_daily: 5`, five requests accepted today, and a `contained` change
- **WHEN** a sixth request passes its checks
- **THEN** no reviewer session ran, the ask names the breaker and is addressed to the orchestrator, `on_wait` received the held breaker once, and `status` shows it held

#### Scenario: reverts trip the breaker {#coding-loop/FR-036/S2}
- **GIVEN** ten accepted requests, one of them already reverted
- **WHEN** a person runs `scr revert` on a second one
- **THEN** the revert is one commit holding the note, and the next request goes to a person until `resume --scr`

#### Scenario: an agent cannot revert {#coding-loop/FR-036/S3}
- **WHEN** `scr revert` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused, and no commit is made

#### Scenario: the orchestrator cannot lift the breaker {#coding-loop/FR-036/S4}
- **GIVEN** a held breaker
- **WHEN** a chat calls `resume --scr --by orchestrator`
- **THEN** it is refused naming the escalation entry, and the breaker still holds

### Requirement: `coding-loop/FR-043` - each landed change has one review record, read and written from a chat, the command line or git

The loop SHALL keep one review record per change it lands: the merge
commit M (`coding-loop/FR-032`), the change's `blast_radius`, the
reviewer's verdict and findings (`coding-loop/FR-019`), and every
`accept`, `reject` and `comment` with its reviewer, actor (agent or
person) and text. The record SHALL live in the loop's database, decided
one call at a time as `coding-loop/FR-014` decides answers, and SHALL be
written after each change as a git note on M under `refs/notes/loop-review`
made with `GATEHOUSE_ACTOR=runner`. `mix lagrange.loop results` SHALL
list landed changes with their state (`unreviewed`, `accepted`,
`rejected`) and the inbox (`coding-loop/FR-037`) SHALL list the
unreviewed ones. `accept CHANGE`, `reject CHANGE --reason TEXT` and
`comment CHANGE TEXT` SHALL add to the record, through the command line
or the loop's MCP server (`coding-loop/FR-009`); an agent and the
orchestrator may comment, and `accept` and `reject` SHALL refuse
`GATEHOUSE_ACTOR=agent` and `--by orchestrator`, since accepting or
rejecting a result is the person's (`coding-loop/FR-054`). A
`contained` or `coupled` change SHALL land after its reviewer passes and
be reviewed after landing. A `critical` change SHALL wait, after its
reviewer passes and before its swap, with an ask for a person's
`accept`; its `reject` SHALL go to a repair run with the reason as a
finding. A comment SHALL become a follow-up draft through the writer of
`coding-loop/FR-041`, naming the change as its origin.

#### Scenario: a contained change reviewed after it lands {#coding-loop/FR-043/S1}
- **GIVEN** a `contained` change whose reviewer passed
- **WHEN** it lands and a person's chat calls `accept` for it
- **THEN** the base held M before the accept, `results` shows the change `accepted` by that person, and `git notes --ref loop-review show M` holds the verdict and the accept

#### Scenario: a critical change waits for a person {#coding-loop/FR-043/S2}
- **GIVEN** a `critical` change whose reviewer passed and whose finish gate passed
- **WHEN** no person has accepted it
- **THEN** the base is unchanged, the inbox holds an ask naming the change, and after a person's `accept` the change lands

#### Scenario: an agent cannot accept {#coding-loop/FR-043/S3}
- **WHEN** `accept` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses and the record is unchanged

#### Scenario: the orchestrator cannot accept {#coding-loop/FR-043/S5}
- **GIVEN** a landed `contained` change C
- **WHEN** a chat calls `accept C --by orchestrator`
- **THEN** it refuses naming the escalation entry, `results` still shows C `unreviewed`, and a `comment` from the same chat is recorded with the actor `orchestrator`

#### Scenario: a comment becomes a draft {#coding-loop/FR-043/S4}
- **WHEN** a person comments on landed change C
- **THEN** the base gains a draft whose proposal names C as its origin and holds the comment, and C's record holds the comment

### Requirement: `coding-loop/FR-044` - a person's rejection of a landed change reverts it or opens a fix

When a person rejects a change that has landed, the runner SHALL revert
its merge commit M with `git revert -m 1 M` on a branch from the base,
grade it with the finish gate and land it as `coding-loop/FR-032` lands a
branch, in a commit made with `GATEHOUSE_ACTOR=runner` whose body holds
the reason. When a landed change depends on the rejected one
(`depends_on`), or the revert conflicts or fails the finish gate, the
runner SHALL NOT revert; it SHALL start a fix run instead: a repair
run (`coding-loop/FR-019`) on a branch `fix/<change>/<run>` from the
base, whose coder receives the reason as a blocking finding against the
rejected change's archived specs and contract, and which is reviewed and
lands as any change does. Either way the record (`coding-loop/FR-043`)
SHALL name the revert or the fix run.

#### Scenario: a rejection reverts {#coding-loop/FR-044/S1}
- **GIVEN** landed change C on which nothing depends
- **WHEN** a person calls `reject C --reason "wrong rounding"`
- **THEN** the base gains a revert of C's merge commit whose body holds the reason, the finish gate passed on it, and `results` shows C `rejected` with the revert named

#### Scenario: a dependent change opens a fix {#coding-loop/FR-044/S2}
- **GIVEN** landed change C, and landed change D that depends on C
- **WHEN** a person rejects C with a reason
- **THEN** the base holds no revert, a fix run starts whose coder's first prompt holds the reason as a finding against C's archived specs, and C's record names that run

## MODIFIED Requirements

### Requirement: `coding-loop/FR-021` — the loop refuses to spend on a start that cannot finish

Before the first coder turn of a change, the loop SHALL check and refuse,
naming each failed check: the change fails `openspec validate --strict`;
the base ref is missing; a tool the product's settings name is missing;
the coder's environment holds a variable matching the product's
`forbidden_env` patterns; the loop's database is unreachable; a
`critical` change whose `finish: [critical:]` names no
`mix gatehouse.mutate` command; the base is red. The base SHALL count as
green when the verdict record (`coding-loop/FR-032`) holds a passing
finish-gate verdict for the head's tree hash, and otherwise when the
finish gate (default `prepush`) passes on the head in a scratch
worktree.
A refusal SHALL spend no coder turn and SHALL be a run event.

#### Scenario: a credential in the environment {#coding-loop/FR-021/S1}
- **GIVEN** `forbidden_env: ["PROD_*"]` and `PROD_DATABASE_URL` set
- **WHEN** a person runs a change
- **THEN** the loop refuses naming the variable, not its value, and no coder turn ran

#### Scenario: a red base {#coding-loop/FR-021/S2}
- **WHEN** the base head is not recorded and the finish gate fails on it before any task
- **THEN** the loop refuses naming the gate's findings, so no coder repairs what it did not break

#### Scenario: a critical change without mutants {#coding-loop/FR-021/S3}
- **GIVEN** `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** a person runs a `critical` change
- **THEN** the loop refuses naming `finish: [critical:]`, and no coder turn ran

#### Scenario: a recorded base {#coding-loop/FR-021/S4}
- **GIVEN** a base whose head the loop recorded when it landed a change
- **WHEN** a person runs a change
- **THEN** no scratch worktree is graded, and the first coder turn starts
