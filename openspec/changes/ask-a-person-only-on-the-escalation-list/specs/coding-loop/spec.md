## ADDED Requirements

### Requirement: `coding-loop/FR-10017` - a coder's blocked note is admitted only for the escalation list

A coder's closing note SHALL name in `blocked.kind` one of the waits
`waits_on_task` and `waits_on_change`, which hold the run as
`coding-loop/FR-779` states, or one of the escalation kinds `data_loss`,
`money`, `security`, `tenant_isolation`, `irreversible`,
`spec_contradiction` and `product_question`. The runner SHALL check a
blocked note, first match wins: evidence naming a queued gate or a busy
seat is judged as a finished turn and gated; kind `missing_machine` naming
an unreachable public source resumes the session with the line of
`coding-loop/FR-2636`; any other `missing_machine` is judged as a finished
turn and gated, so the runner meets the environment fault itself; any kind
not on the two lists, a string `blocked` among them, SHALL be refused and
resume the same session with a line that starts "decide with the best
practice and record it", or with the line of `coding-loop/FR-780` naming
`verification/FR-1389` when the evidence names a declared test edit; the
same refused note from the resumed session SHALL be judged as a finished
turn and gated, never parked as an ask. A kind not on the lists SHALL
never be admitted. An admitted escalation SHALL park only its run, with
the ask `blocked: task ID: KIND: TEXT (evidence: EVIDENCE)`; the loop's
tasks of other changes SHALL go on. The coder's system prompt and the
loop branch of `lagrange-lane-protocol` SHALL name the escalation kinds
and the refusal.

#### Scenario: block kinds admitted or refused {#coding-loop/FR-10017/S1}
- **GIVEN** a note per row of this table, each with evidence "file x.ex:1"
- **WHEN** the runner checks it
- **THEN** it gets the row's result

| kind | result |
|---|---|
| `data_loss` | admitted |
| `money` | admitted |
| `security` | admitted |
| `tenant_isolation` | admitted |
| `irreversible` | admitted |
| `spec_contradiction` | admitted |
| `product_question` | admitted |
| `needs_person` | refused |
| `whatever` | refused |
| a string `blocked` | refused |
| `missing_machine` | gated |

#### Scenario: a refused note twice is gated, not asked {#coding-loop/FR-10017/S2}
- **GIVEN** a turn whose note sets `blocked` to kind `needs_person`, then the same note from the resumed session
- **WHEN** the runner judges each turn
- **THEN** the first resumes the session with "decide with the best practice and record it", the second is gated with no ask, and no inbox item of kind `ask` opens

#### Scenario: an admitted escalation parks with its kind {#coding-loop/FR-10017/S3}
- **GIVEN** a note of kind `product_question`, text "keep or delete an expired invite", evidence "design.md:12"
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 1.1: product_question: keep or delete an expired invite (evidence: design.md:12)`

### Requirement: `coding-loop/FR-10018` - an environment fault never becomes an ask

A fault of the machine and not of the diff SHALL NOT park a run on a
question. A run whose process died with its work kept
(`coding-loop/FR-381`) SHALL be answered `resume` by the watch in the
tick that reaps it; past `Reap.limit/0` such answers the run SHALL stay
parked for the orchestrator with an alert keyed `harness:CHANGE:TASK:orphaned`, and SHALL
NOT be escalated to a person. A slot whose git deps stay off `mix.lock`
after the runner's refetch (`coding-loop/FR-2241`) SHALL hold its run with
no ask on the hold `env:slot-deps`, which lifts on the next watch pass so
the change starts again and refetches; the `verdict` event carries
`blocked_kind` `environment`. When one task has met
`Blocked.env_limit/0` (3) environment holds, the runner SHALL open an
alert addressed to the orchestrator keyed `harness:CHANGE:TASK:CAUSE`;
it SHALL NOT open an ask.

#### Scenario: a fault resumes {#coding-loop/FR-10018/S1}
- **GIVEN** a run whose loop was orphaned with its worktree kept
- **WHEN** the watch runs one tick
- **THEN** the run is parked with its tree kept and the rule's `resume` answer is recorded in that tick, before any second tick

#### Scenario: slot deps off the lock hold with no ask {#coding-loop/FR-10018/S2}
- **GIVEN** a slot whose deps the refetch cannot bring to the lock
- **WHEN** the runner starts the task
- **THEN** the run waits with no ask on the hold `env:slot-deps`, the hold lifts on the next pass, and no alert opens before the third such hold of the task

#### Scenario: past the limit the orchestrator is alerted, the person is not asked {#coding-loop/FR-10018/S3}
- **GIVEN** a run the watch resumed `Reap.limit/0` times, each ended the same way
- **WHEN** the watch reaps it again
- **THEN** an alert addressed to the orchestrator is open and the ask's addressee is not `person`

### Requirement: `coding-loop/FR-10019` - an act a standing grant covers is decided by the steward

The steward SHALL decide by rule an item whose act a grant of the
steward policy's `grants:` table (`coding-loop/FR-904`) covers, and SHALL
write the grant id on its audit row and on the item's decision. The act
kinds `scr_accept`, `scr_reject`, `person_commit`, `contract_patch`,
`test_delete` and `held_for_other` MAY be listed by a grant `to:
steward`; for these kinds alone the not-granted list of
`coding-loop/FR-905` SHALL NOT apply. An act no grant covers SHALL stay
the person's. The grant SHALL be read only from the policy; no other file
or setting SHALL grant.

#### Scenario: a granted act is decided by the steward {#coding-loop/FR-10019/S1}
- **GIVEN** a policy with grant `13` `to: steward` listing `scr_accept` for the repository, and an SCR item waiting on the person
- **WHEN** the steward pass runs
- **THEN** the SCR is accepted, the audit row names grant `13`, and no ask stays open

#### Scenario: an ungranted act stays the person's {#coding-loop/FR-10019/S2}
- **GIVEN** the same item and a policy whose grants do not list `scr_accept`
- **WHEN** the steward pass runs
- **THEN** the item stays open for the person and no audit row decides it

### Requirement: `coding-loop/FR-10020` - product questions are asked ahead and a reversible default is provisional

Before a change's first task the planner SHALL collect the change's open
questions, as `coding-loop/FR-699` reads them, into one batch for the
person. Until a question is answered a coder SHALL take its reversible
default, record it in the closing note's `decisions` with `provisional:
true` and the question's key, and go on. An answer that differs from a
recorded provisional default SHALL file an SCR against the change.

#### Scenario: a provisional default recorded {#coding-loop/FR-10020/S1}
- **GIVEN** a change with one open question and a coder note whose `decisions` holds a provisional default for it
- **WHEN** the runner closes the task
- **THEN** the task commits, and the `closed` event lists the decision with `provisional: true` and the question's key

#### Scenario: a different answer becomes an SCR {#coding-loop/FR-10020/S2}
- **GIVEN** that recorded provisional default and a person's answer that differs from it
- **WHEN** the answer is recorded
- **THEN** an SCR naming the task and both choices is filed and no task is reopened by hand

### Requirement: `coding-loop/FR-10021` - every coder hand-back carries decisions and proposals

The closing note's schema SHALL hold `decisions`, each with `choice` and
`source` one of `spec`, `design` and `best_practice`, and `proposals`,
each with `kind` one of `risk`, `debt` and `spec_gap` and its text. The
runner SHALL record both on the task's `closed` event. The steward SHALL
turn each proposal into a draft change, or add it to the open draft
whose name or proposal the proposal's words match, once per proposal.

#### Scenario: proposals become drafts {#coding-loop/FR-10021/S1}
- **GIVEN** two closed events, one with a `spec_gap` proposal no open draft matches and one with a `debt` proposal an open draft matches
- **WHEN** the steward pass runs twice
- **THEN** one new draft holds the first, the matching draft's proposal holds the second, and the second pass writes nothing

### Requirement: `coding-loop/FR-10022` - asks per 50 closed tasks is measured and alerted

`mix lagrange.loop metrics --json` SHALL report `asks_per_50_closed`,
the asks parked per 50 tasks closed over the window, and
`environment_ask_share`, the share of those asks whose cause is an
environment fault. When `asks_per_50_closed` is 1 or more the watch SHALL
open one alert addressed to the orchestrator for the day.

#### Scenario: the metric and its alert {#coding-loop/FR-10022/S1}
- **GIVEN** a day with 100 closed tasks and 3 asks, 2 of them environment faults
- **WHEN** `metrics --days 1 --json` runs and the watch ticks
- **THEN** `asks_per_50_closed` is 1.5, `environment_ask_share` is 0.67, and one orchestrator alert is open for the day
