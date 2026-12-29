## ADDED Requirements

### Requirement: `coding-loop/FR-1653` - the steward answers the common asks by written rules

A steward policy entry with `action: :answer` and `limits: [rule: NAME]` SHALL
answer an open orchestrator ask of a run, with no model, by the rule NAME of
`Lagrange.Loop.Steward.AskRules`: `base_conflict`, `waits_on_task`,
`harness_fixed` or `overflow` (continue when the rest's estimate fits a new
session's soft share, split when it does not). Each answer text SHALL end
with `(steward rule NAME)`. A rule whose trigger does not hold SHALL skip the
ask without recording it as done. An ask SHALL count only while open: no later
`closed` row and no later ask of its run. A rule entry SHALL answer one run at
most `per_run` times (default 2) and then escalate, and all rule answers and
closes of a UTC day SHALL stop at the policy cap `answers_per_day` (default
60) with one `budget` escalation that day. The policy SHALL refuse an unknown
rule and a rule on an action other than `:answer` or `:close`.
A live pass SHALL read no hold, cap or other row of the database for an ask
that is not open.

#### Scenario: each rule answers its own kind of ask {#coding-loop/FR-1653/S1}
- **GIVEN** asks of a base conflict, a wait on an earlier task of the same change (open on main, and ticked on main), a harness fault followed by a passed verdict, and an overflow whose rest fits and one whose rest does not
- **WHEN** each rule decides each ask
- **THEN** each rule answers only its own kind, with the merge, wait or go-on, rerun, continue or split text; the policy refuses a rule its action does not know

#### Scenario: a live rule answers once within its caps {#coding-loop/FR-1653/S2}
- **GIVEN** a live rule entry and open and closed asks of several runs
- **WHEN** steward passes run
- **THEN** each open ask is answered once, a closed ask never, a run past `per_run` escalates, and the day stops at `answers_per_day`

#### Scenario: closed asks cost a pass no database read {#coding-loop/FR-1653/S3}
- **GIVEN** a live rule entry and a stream of twelve asks, each closed
- **WHEN** a steward pass runs
- **THEN** it sends the database as many queries as a pass over an empty stream

### Requirement: `coding-loop/FR-1654` - the steward closes an ask its run can no longer take

A policy entry with `action: :close` and `limits: [rule: "no_answer"]` SHALL
close an open ask whose change is archived on main or whose asking task is
ticked on main, with the reason, and SHALL leave every other ask open. A
`:close` entry SHALL name a rule.

#### Scenario: an ask of a ticked task is closed {#coding-loop/FR-1654/S1}
- **GIVEN** an ask of task 1.1, ticked on main, and an ask of task 1.2, open on main
- **WHEN** a live pass runs the `no_answer` entry
- **THEN** the first ask is closed with "ticked on main" and the second stays open

### Requirement: `coding-loop/FR-1655` - a rule entry goes live by its own shadow pass

A rule entry SHALL decide its first live pass in shadow (a trial) and record
the asks it decided. The next live pass SHALL make it live when its trial
decided one ask or more and none failed, with one `promoted` escalation. A
failed trial SHALL keep it in shadow with one `promotion` escalation. A
changed entry SHALL start over in shadow. No policy flag SHALL make a rule
live.

#### Scenario: shadow first, live after, a changed entry starts over {#coding-loop/FR-1655/S1}
- **GIVEN** a new rule entry and an open ask it answers
- **WHEN** three live passes run, and the entry's limits change before the third
- **THEN** the first pass answers nothing and records a trial, the second promotes the entry and answers, and the third decides in shadow again

### Requirement: `coding-loop/FR-1656` - the steward answers in the ask's own repository

The host's answer and close SHALL decide the run through `Lagrange.Loop.Decide`
in the root the ask row names, else the steward's checkout, as the
orchestrator with person `steward`; a close SHALL withdraw the run with its
reason.

#### Scenario: answer and close decide the run in its repository {#coding-loop/FR-1656/S1}
- **GIVEN** two runs waiting on asks in a repository other than the steward's checkout
- **WHEN** the host answers the first and closes the second
- **THEN** the first run's item holds the answer for delivery and the second run is withdrawn with the reason and its item closed

### Requirement: `coding-loop/FR-1657` - an account with no sign-in takes no turn and is told from a spent quota

An account directory of the turn pool holding the agent CLI's `.claude.json`
and no `.credentials.json` SHALL count as having no sign-in, read from the
directory without asking the CLI. The pool SHALL schedule no turn on it, and
the preflight SHALL report it as `no_sign_in`, apart from an account whose
usage limit is spent, reported as `quota` with its reset time.

#### Scenario: no turn on an account never signed in {#coding-loop/FR-1657/S1}
- **GIVEN** a pool of account one, never signed in, and account two, signed in
- **WHEN** turns run
- **THEN** every turn runs on two, and once one is signed in it takes turns again

#### Scenario: the start tells no sign-in from a spent quota {#coding-loop/FR-1657/S2}
- **GIVEN** account one never signed in and account two with a usage-limit hold until T
- **WHEN** the preflight reads the sign-ins
- **THEN** one is `no_sign_in` and two is `quota` until T

### Requirement: `coding-loop/FR-1658` - the health pass alerts on no sign-in and on a spent quota

The health pass SHALL raise `account:no_sign_in:DIR` for each pool account
kept as having no sign-in, naming its login command, and `account:quota:DIR`
for each account whose usage limit is spent, naming its reset time.

#### Scenario: one alert for each {#coding-loop/FR-1658/S1}
- **GIVEN** account one with no sign-in and account two with a spent quota
- **WHEN** the health pass runs
- **THEN** it finds `account:no_sign_in:` of one and `account:quota:` of two, and neither key of the other account

### Requirement: `coding-loop/FR-1659` - the health pass alerts under the disk floor

`mix lagrange.loop health --disk PATH:PATH` SHALL raise `disk:PATH` for each
path with less than 10% free, naming its free share and the worktree sweep.

#### Scenario: a path under the floor {#coding-loop/FR-1659/S1}
- **GIVEN** a path with 3% free, one with 50% free and one that cannot be read
- **WHEN** the health pass runs
- **THEN** it finds only `disk:` of the first, naming 3.0% free

### Requirement: `coding-loop/FR-10016` - the steward authorises a heavy check on a seat by standing rule

A policy entry with `action: :answer` and `limits: [rule: "heavy_seat"]` SHALL
answer, with no model and no person, an open orchestrator ask whose blocked
note is `needs_person` and asks to authorise, approve or allow a heavy check:
a heavy, prepush, full-suite or compiled run, or a run on a seat, since the
loop host's seats route heavy work. The answer SHALL say that a heavy check
runs on a seat through the host's `mix` or `mix lagrange.focus`, that a
prepush or the full suite is the loop's own run on a seat (`gates/FR-1580`)
and starts from no turn, and that the run finishes its task. The rule SHALL
skip an ask whose note names a deploy, a converge, sudo or root, production,
a credential, secret or token, a sign-in, a contract, a push, merge or
landing, spending, or a deletion, and every ask of another kind.

#### Scenario: a heavy check on a seat is authorised {#coding-loop/FR-10016/S1}
- **GIVEN** the `needs_person` asks "authorise a heavy prepush measurement on a seat of the loop host" of task 3.2 and "authorise a compiled test build on a seat" of task 5.1, and `needs_person` asks of a measurement after the deploy, a converge, sudo and a contract approval
- **WHEN** the `heavy_seat` rule decides each
- **THEN** it answers the first two by standing rule naming their tasks, skips the others and every other rule's ask, and the policy takes a `heavy_seat` entry
