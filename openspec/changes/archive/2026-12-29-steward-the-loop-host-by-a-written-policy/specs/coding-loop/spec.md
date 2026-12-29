## ADDED Requirements

### Requirement: `coding-loop/FR-365` - the steward acts only by its policy

The host steward SHALL take an action only when the host's policy file names
the action, the repository and the trigger, and the action's own preconditions
hold: a land on a green prepush of the exact tree, a converge whose
`--check` diff touches only roles the policy lists, a staging deploy of a
green main. It SHALL treat a policy file it cannot parse as one that allows
nothing. Each action SHALL leave one decision-log row, written by the steward's
runner before and after the action, naming the trigger row, the policy entry,
the command and its result.

#### Scenario: an allowed land {#coding-loop/FR-365/S1}
- **GIVEN** a policy that allows landing Lagrange batches, and a batch whose prepush is green on its exact tree
- **WHEN** the steward reads the green row
- **THEN** it runs the land command once, and the decision log holds a start row and a result row naming the policy entry

#### Scenario: a converge outside the listed roles {#coding-loop/FR-365/S2}
- **GIVEN** a policy that allows converging the `loop_host` role, and a `--check` diff that also changes the `firewall` role
- **WHEN** the steward considers the converge
- **THEN** it does not converge and escalates the diff

#### Scenario: an unreadable policy {#coding-loop/FR-365/S3}
- **GIVEN** a policy file with a syntax error
- **WHEN** the steward starts
- **THEN** it takes no action, and the digest names the file and the error

### Requirement: `coding-loop/FR-366` - the steward is a separate identity that never approves its own work

The steward SHALL run as its own host account with its own key, hold no
production credential, and mark each commit and decision row it makes with
`Acted-By: steward`. It SHALL refuse to approve, land or deploy a change any
of whose commits carries `Acted-By: steward` or was written by a session the
steward started, and SHALL escalate it instead.

#### Scenario: a draft it wrote {#coding-loop/FR-366/S1}
- **GIVEN** a fix lane the steward started, now green and ready to land
- **WHEN** the steward considers landing it
- **THEN** it does not land it and the digest lists it for the orchestrator or person

#### Scenario: no production reach {#coding-loop/FR-366/S2}
- **GIVEN** the steward's account on the loop host
- **WHEN** its environment and key files are listed
- **THEN** none names a production host or key

### Requirement: `coding-loop/FR-367` - the steward has a budget and a kill switch

The steward SHALL stop acting for the rest of the UTC day when its turns or
tokens reach the policy's daily caps, and escalate once that it stopped. It
SHALL end an action that runs past the policy's timeout and record it as
failed. It SHALL stop and escalate when it is about to take an action that
it already took three times on the same trigger with no new row in between.
`mix lagrange.loop pause --steward` SHALL stop it before its next action,
and its runner SHALL check the pause before every action.

#### Scenario: the daily cap {#coding-loop/FR-367/S1}
- **GIVEN** a policy cap of 40 turns and a steward that has spent 40 today
- **WHEN** a new ask row lands
- **THEN** the steward takes no action, and the digest says it stopped at its cap until 00:00 UTC

#### Scenario: the kill switch {#coding-loop/FR-367/S2}
- **GIVEN** a steward with two queued actions
- **WHEN** a person runs `mix lagrange.loop pause --steward`
- **THEN** neither action starts, and `status` shows the steward paused with who paused it

#### Scenario: a thrash {#coding-loop/FR-367/S3}
- **GIVEN** a steward that reran the same failed step on the same commit three times with no new verdict row
- **WHEN** it would rerun it a fourth time
- **THEN** it stops acting on that trigger and escalates it

### Requirement: `coding-loop/FR-368` - what the policy cannot allow goes to one digest

The steward SHALL escalate, and never act on, a trigger that touches product
behaviour, money, stock, tenants, security, production, a loosened guard or
approval of its own work, whatever the policy says. It SHALL keep one open
digest item for the person, updating it in place with each escalation, its
trigger and the options it sees, and SHALL send the alert channel one notice
per digest update at most once an hour.

#### Scenario: a product change {#coding-loop/FR-368/S1}
- **GIVEN** a policy that by mistake allows approving every draft, and a draft that changes a product screen
- **WHEN** the steward considers approving it
- **THEN** it does not approve it and the digest lists it as product behaviour

#### Scenario: many escalations, one item {#coding-loop/FR-368/S2}
- **GIVEN** five escalations within an hour
- **WHEN** the person opens the inbox
- **THEN** there is one digest item listing five entries, and the alert channel sent one notice

### Requirement: `coding-loop/FR-369` - metrics shows asks, red idle time, untouched runs and wake cost

`mix lagrange.loop metrics` SHALL show, for each day, the asks raised, the
median and largest age of the asks open at the day's end, the minutes the
host held a red verdict with no queued or running work, and the share of
runs that closed with no answer, approval or command from a person or the
orchestrator. It SHALL also show the wake-ups of the orchestrator session
that day, and the tokens per wake (median and largest), summed from
`Lagrange.Loop.Spend` over the turns each wake started. A wake is a turn of a
session the policy names as the orchestrator that begins with a host event
(an alert, an inbox item, a waiter's exit) and not with a person's message.
With `--weeks N` it SHALL show both figures per ISO week with the change from
the week before, and SHALL open one inbox item when wakes per day or tokens
per wake in a week is not below the week before, until the policy's floor for
that figure is reached.

#### Scenario: a day's new figures {#coding-loop/FR-369/S1}
- **GIVEN** on one day 12 asks, three of them open at the end aged 2, 5 and 9 hours, a red verdict idle from 03:00 to 03:40, and 10 runs of which 7 closed with only steward and rule actions
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 12 asks, median age 5 h, largest 9 h, 40 red idle minutes and an untouched share of 0.7

#### Scenario: wakes and their cost {#coding-loop/FR-369/S2}
- **GIVEN** an orchestrator session with 4 turns on one day: 3 started by host events costing 20000, 50000 and 90000 tokens in Spend, and 1 started by a person's message
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 3 wakes, median 50000 tokens per wake and largest 90000, and the person's turn is not counted

#### Scenario: a week that does not fall {#coding-loop/FR-369/S3}
- **GIVEN** week W46 with 6 wakes a day at 40000 tokens per wake, week W47 with 6 wakes a day at 45000, and a policy floor of 2 wakes a day
- **WHEN** `metrics --weeks 2` runs
- **THEN** it shows W47 with wakes 0 percent and tokens +12.5 percent against W46, and one inbox item is open naming tokens per wake

### Requirement: `coding-loop/FR-439` - one verdict waiter per batch chain wakes the orchestrator only when it must

The host SHALL keep one verdict waiter per chain of batches (the batches a
landing order sends one after another on one repository), created with the
chain's first batch, joined by each later batch, and ended when the chain
ends. The waiter is a runner process and SHALL start no model turn while it
waits. It SHALL wake the orchestrator or the person only on a red verdict
that no rule of `act-on-every-red-verdict-at-once` handles, on an ask outside
the policy (`coding-loop/FR-365`), or once when every batch of the chain is
green. A red a rule handles, an ask the policy answers and a green batch
that is not the last of its chain SHALL wake no one.

#### Scenario: a chain of three batches {#coding-loop/FR-439/S1}
- **GIVEN** a chain of three batches, where the second goes red once on a failure a rule reruns, and then all three are green
- **WHEN** the chain runs
- **THEN** one waiter existed, and the orchestrator was woken exactly once, when the third batch went green

#### Scenario: a red nobody handles {#coding-loop/FR-439/S2}
- **GIVEN** a chain whose first batch fails a step that no rule handles
- **WHEN** the verdict row arrives
- **THEN** the orchestrator is woken at once, naming the batch and the failed step, and the chain's waiter stays open for the other batches

#### Scenario: an ask the policy answers {#coding-loop/FR-439/S3}
- **GIVEN** an overflow ask of a shape the policy lists, raised during a chain
- **WHEN** the steward answers it
- **THEN** no wake occurs and the answer is a decision-log row

#### Scenario: no second waiter {#coding-loop/FR-439/S4}
- **GIVEN** a chain with a waiter and a second batch added to it
- **WHEN** the waiters are listed
- **THEN** there is one waiter for the chain
