## MODIFIED Requirements

### Requirement: `coding-loop/FR-013` — a spent subscription pauses its account's loops, it does not fail the task

When a coder, reviewer or planner session ends refused for `:rate_limit` or
`:quota` (`model-access/FR-066`), whether the agent CLI wrote a structured
refusal or only printed its usage limit line and exited, the loop SHALL NOT
count the turn against the task's repair bound and SHALL NOT end as harness
fault. It SHALL hold the refused turn's account until the refusal's reset
time, or for the configured `limit_wait` when the refusal names none, so that
no loop on the host starts a session on that account (`coding-loop/FR-011`),
and SHALL NOT hold another account. An account is the agent CLI's
configuration directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), where its
sign-in and its usage limit live; with a pool (`coding-loop/FR-240`) a refused
new session starts again at once on another account. A reset already past
SHALL retry at once. When every account the turn may use is held, the turn
SHALL start no session and SHALL never wait in place: it SHALL end at once as
refused, the coder's run parked with the ask `limit refused: ` and the time
the hold ends, its turn slot and its loop slot freed, and a reviewer's finish
SHALL end the run without a person's question. The loop SHALL open a notice
for the orchestrator (`coding-loop/FR-054`) with the reason and the time the
hold ends. The watch's settle pass (`coding-loop/FR-1927`) SHALL run one probe
session (one turn, no tools, the fallback model, through the same accounts and
holds) on a tick where a run parked by a refusal has waited its settle age,
and SHALL retry those runs only when the probe ended with an answer and no
refusal; a refused probe holds its account as a refused turn does. A turn
refused three times in a row with a reset already past (from a rejected
`rate_limit_event` or read from the result text), each retried at once,
SHALL end as a harness fault and a notice naming the refusal's text.
With providers declared the hold is the refused turn's provider
(`coding-loop/FR-184`), and a `:quota` reset later than
`loop: [switch_after:]`, or none, ends the batch for the next pick
(`coding-loop/FR-185`) instead of parking its run.
A turn whose result text is the agent CLI's usage-limit line or a billing
refusal (the account cannot use its subscription), whether or not the
result is marked an error, SHALL be read as refused: `:quota` for a
billing refusal and the limit's kind otherwise. Such a turn SHALL never
count as a finished turn, a converged task or a run's result; its account
SHALL be held as above and passed over by the pool, and the notice SHALL
open within 5 minutes of the refusal, once per account and refusal.

#### Scenario: a limit mid-change {#coding-loop/FR-013/S1}
- **GIVEN** a task whose first check failed, or an agent CLI that prints "You've hit your 5-hour limit" and exits 1
- **WHEN** its repair turn is refused for `:quota` with a reset at 18:00, or the fake CLI is called
- **THEN** the turn ends at once with the run waiting on the ask `limit refused: ` naming 18:00, the task's repair count unchanged, the account held until 18:00, the orchestrator's inbox holding a notice with the reason and 18:00, no second session started and no harness fault

#### Scenario: the other loops on the account {#coding-loop/FR-013/S2}
- **GIVEN** two loops on one account
- **WHEN** a coder turn of the first is refused for `:quota`
- **THEN** the second starts no session until the same reset time and parks its run at once, and its turn in progress completes

#### Scenario: no reset time {#coding-loop/FR-013/S3}
- **GIVEN** `limit_wait` set to 10 minutes
- **WHEN** a coder turn is refused for `:rate_limit` with no reset time
- **THEN** the account is held for 10 minutes and the run is parked at once on the refusal

#### Scenario: a loop on another account keeps running {#coding-loop/FR-013/S4}
- **GIVEN** a hold for a refusal on one account and a loop running on another account
- **WHEN** the second loop starts a coder turn
- **THEN** the turn starts at once, and `status` lists the hold with the account it belongs to

#### Scenario: a refusal that repeats past its reset ends as a fault {#coding-loop/FR-013/S5}
- **GIVEN** a coder turn refused for a limit three times in a row, each with a reset already past
- **WHEN** the third refusal is read
- **THEN** the run ends as a harness fault and a notice names the refusal's text; a rejected event with a future reset parks the run instead and is never a fault

#### Scenario: a refused new session moves to another account of the pool {#coding-loop/FR-013/S6}
- **GIVEN** the pool `one` and `two` and a new-session coder turn running on `one`
- **WHEN** the turn is refused for `:quota` with a reset at 18:00
- **THEN** `one` is held until 18:00, and the turn starts again at once on `two`

#### Scenario: a billing refusal in a result not marked an error is no finished turn {#coding-loop/FR-013/S7}
- **GIVEN** the pool `one`, `two` and `three`, none held, and a coder turn on `one` whose stream ends with a result, `is_error` false, whose text says the account cannot use its Claude subscription
- **WHEN** the runner reads the turn, the turn starts again on `two`, and that turn ends with a result whose text says it hit the Claude limit
- **THEN** neither turn counts as finished and no task converges or ticks from them, `one` is held as `:quota` and `two` as refused, the turn starts again on `three`, and the orchestrator's inbox holds one notice per held account within 5 minutes

#### Scenario: the watch retries a refused run once a probe is accepted {#coding-loop/FR-013/S8}
- **GIVEN** a run parked on `limit refused: ` older than the settle age
- **WHEN** the settle pass runs with a probe the CLI refuses, then with one it answers
- **THEN** the first pass leaves the run waiting and the refused probe holds its account; the second retries the run; a tick with no such run runs no probe

#### Scenario: a refused review ends at once {#coding-loop/FR-013/S9}
- **GIVEN** a reviewer session refused for a limit, or a review on a held account
- **WHEN** the review runs
- **THEN** it answers `unknown` naming the refusal at once, starts no second session and asks no person

## ADDED Requirements

### Requirement: `coding-loop/FR-1954` - one agent session scheduler seats every headless session on a host

A loop host SHALL keep one agent session scheduler: a seat store under the
host profile's root that every headless agent CLI session on the host takes a
seat from before it starts and gives back when it ends, the seat naming its
workload (`loop`, `lane` or a foreign workload's name), its Unix user, its
unit and its working directory. Loop turns SHALL take seats through
`Lagrange.Loop.Accounts`; orchestrator lanes and other workloads SHALL take
them through the command `lagrange-agent-seat WORKLOAD -- claude ARGS`, which
a workload calls instead of `claude -p` and which runs the CLI unchanged once
seated. The scheduler SHALL reserve `loops_reserved` (default 0.10) of the
host's seats, and of the seats a CLI refusal frees, for loop turns, whatever
other workloads ask. When the agent CLI refuses a session, the scheduler SHALL
seat no new session of any workload until one probe is accepted, and SHALL
then give the first seats back to the loops. A workload that does not call the
wrapper is still seen by `coding-loop/FR-1955`; the scheduler SHALL never
stop, edit or throttle a running session of any workload.

#### Scenario: a foreign workload seats through the wrapper {#coding-loop/FR-1954/S1}
- **GIVEN** a host with 4 seats, `loops_reserved: 0.25`, and a foreign workload holding 3 seats through `lagrange-agent-seat stand -- claude -p`
- **WHEN** the foreign workload asks a fourth seat and a loop turn asks one
- **THEN** the foreign workload waits and the loop turn is seated

#### Scenario: after a refusal the loops are seated first {#coding-loop/FR-1954/S2}
- **GIVEN** a refusal that stopped new seats, a lane and a loop turn both waiting
- **WHEN** a probe is accepted
- **THEN** the loop turn takes the first freed seat and the lane the next

#### Scenario: the wrapper runs the CLI unchanged {#coding-loop/FR-1954/S3}
- **GIVEN** a fake CLI that echoes its arguments and its standard input
- **WHEN** `lagrange-agent-seat lane -- FAKE -p --model x` runs with a prompt on its standard input
- **THEN** the output holds the same arguments and prompt, the exit status is the CLI's, and the seat is free afterwards

### Requirement: `coding-loop/FR-1955` - the host usage watch names a foreign workload that takes over the agent sessions

The health pass (`coding-loop/FR-1616`) SHALL read the agent CLI session
records of every account home on the host that the loop's user may read
(`~/.claude/projects` and `~/.config/lagrange/claude/*/projects`), weigh each
assistant record's usage once per message id with the loop's weights
(`Lagrange.Loop.Weights`), sum the records of the last `window_s` (default two
hours) by working directory, and attribute each directory to a workload:
`loop` under a loop root, `lane` under a lane root, else a foreign workload
named by its directory and by the systemd unit of a running `claude` process
whose unit's working directory holds it. It SHALL find
`agent-share:<workload>` when a foreign workload's share of the window is at
least `foreign_share` (default 0.25), and `agent-share:loops` when the loops'
share is under `loops_reserved` (default 0.10) while other workloads used the
window; each finding names the workload, its unit or "no unit", its share,
its session count and the loops' share, and is an alert item of
`coding-loop/FR-1617`, resolved when its condition leaves. The `lagrange_host`
role SHALL grant the loop's user read access to those directories of each
account home it lists. The watch only reports: it SHALL never stop, edit or
throttle a foreign workload.

#### Scenario: a foreign workload over its share {#coding-loop/FR-1955/S1}
- **GIVEN** fixture homes where a directory owned by a fake unit used 64% of the last two hours, lanes 32% and loops 4%
- **WHEN** the watch reads them
- **THEN** it finds `agent-share:` for that directory naming the unit, 64%, its session count and the loops' 4%

#### Scenario: a foreign workload under its share {#coding-loop/FR-1955/S2}
- **GIVEN** a foreign directory with 10% of the window
- **WHEN** the watch reads it
- **THEN** it finds nothing for that directory

#### Scenario: the loops under their reserved share {#coding-loop/FR-1955/S3}
- **GIVEN** loops at 4% of a window lanes and a foreign workload used
- **WHEN** the watch reads it
- **THEN** it finds `agent-share:loops` naming the loops' share

#### Scenario: old records and repeated message ids {#coding-loop/FR-1955/S4}
- **GIVEN** records older than the window and an assistant message repeated once per content block
- **WHEN** the watch reads them
- **THEN** the old records count nothing and the repeated message counts once
