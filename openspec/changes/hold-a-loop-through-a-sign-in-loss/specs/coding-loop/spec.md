## ADDED Requirements

### Requirement: `coding-loop/FR-384` - a sign-in loss holds the turn instead of ending the loop

When no account a coder turn may use is signed in, `Lagrange.Loop.Accounts`
SHALL NOT return a fault. It SHALL tell its notifier once that the turn
waits, with the time of the next check and the ceiling, wait until the
earliest sign-in hold lifts, and run the turn again; the turn is the
sign-in check. A turn that is signed in on any account SHALL end the wait.
The wait SHALL be bounded by `sign_in_wait` seconds (default 7200, counted
from the first loss of the turn). Past the ceiling the runner SHALL park
the task run with an ask that names the login command of each account,
SHALL open a question for the person, and SHALL NOT end the loop `failed`.
`sign_in_wait` of 0 SHALL keep the earlier behaviour. The fault text SHALL
name `claude /login` and SHALL NOT name `CLAUDE_CODE_OAUTH_TOKEN`.

#### Scenario: a loss that clears resumes the turn {#coding-loop/FR-384/S1}
- **GIVEN** a pool of two accounts whose first two turns answer not signed in and whose third turn is signed in, `limit_wait` 30 s and `sign_in_wait` 7200 s on a test clock
- **WHEN** a coder turn is run
- **THEN** the turn returns the third turn's result, the notifier was told of one wait, the clock advanced by at most one `limit_wait`, and no `harness_fault` event is recorded

#### Scenario: a loss past the ceiling parks with the login command {#coding-loop/FR-384/S2}
- **GIVEN** the pool of S1 whose turns never sign in and `sign_in_wait` 120 s
- **WHEN** a coder turn is run through the runner
- **THEN** the task run is parked with an ask naming the login command of both accounts, one question is open for the person, the loop outcome is not `failed`, and the wait lasted no more than 120 s plus one `limit_wait` on the test clock

#### Scenario: the ceiling at zero keeps today's fault {#coding-loop/FR-384/S3}
- **GIVEN** the pool of S1 and `sign_in_wait` 0
- **WHEN** a coder turn is run
- **THEN** the turn returns the fault at once and the fault text names `claude /login`

### Requirement: `coding-loop/FR-385` - the watch restarts a loop that only a harness fault ended

When the newest loop of an approved change ended `failed`, its last task
run was parked with an ask starting "harness fault:", and no limit hold of
the host's accounts stands, `Lagrange.Loop.Watch.decide/2` SHALL start the
change again, at most `harness_restarts` times per change (default 2).
Past the count, and for every loop that ended `failed` or `stalled` for any
other reason, it SHALL keep the change in the waiting list as before. While
a hold stands, the waiting reason SHALL name the hold's end.

#### Scenario: a fault-ended loop restarts once its hold lifts {#coding-loop/FR-385/S1}
- **GIVEN** a change whose newest loop ended `failed` on a harness fault, with a sign-in hold that ends at T
- **WHEN** the watch decides before T and again after T
- **THEN** the first decision keeps the change waiting with a reason naming T, and the second starts it

#### Scenario: another failure is not restarted {#coding-loop/FR-385/S2}
- **GIVEN** a change whose newest loop ended `failed` after three red verdicts, and no hold
- **WHEN** the watch decides
- **THEN** the change stays waiting with the existing "does not start it again" reason

#### Scenario: restarts are bounded {#coding-loop/FR-385/S3}
- **GIVEN** a change whose last three loops each ended on a harness fault, and `harness_restarts` 2
- **WHEN** the watch decides with no hold
- **THEN** the change stays waiting and the reason names the count
