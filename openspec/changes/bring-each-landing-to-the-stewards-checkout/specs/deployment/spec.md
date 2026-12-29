## MODIFIED Requirements

### Requirement: `deployment/FR-12260` - a loop host converges itself from the landed main of the mirror it names

When `lagrange_loop_self_converge` names a mirror row, the post-receive hook of that mirror SHALL write the sha a push moved `main` to into the request directory, which only the loop owner may write, and SHALL write nothing for a pusher who may not. A root oneshot unit SHALL take the newest request and SHALL refuse a sha the mirror's `main` does not hold, one that does not descend from the commit the host was last converged to, and a request that is no hex sha. It SHALL run the play an operator's converge left on the host, with the roles of the landed commit and the tags `base` and `loop_host`. When neither `packages/*/priv/ansible` nor `services.env` differs between the two commits, it SHALL run only the tasks of that play that bring the steward's own checkout to the landed commit and compile it, because the steward runs from that code, and SHALL move the `commit` line of the host's source record. Each accepted or refused sha SHALL end in one `converge` verdict row. A refusal or a failed play SHALL be red and SHALL fail the unit, and the converged commit SHALL stay as it was. A request written during a run SHALL cost one more run, at the newest sha.

#### Scenario: a landed role runs the kept play with the roles of that commit {#deployment/FR-12260/S1}
- **GIVEN** a host converged to the first commit of its mirror's main, and a landed commit that changes a role file
- **WHEN** the unit takes the request
- **THEN** the play runs once in the kept directory with that commit's roles, the row is green, the converged commit is the landed one, and nothing else of the commit is on the host

#### Scenario: a landing that changes no role brings the steward's checkout to it {#deployment/FR-12260/S2}
- **GIVEN** the same host and a landed commit that changes only `lib/`
- **WHEN** the unit takes the request
- **THEN** the play runs once for the tasks of the steward's checkout alone, the `commit` line of the source record names the landed commit, and the row is green

#### Scenario: a commit main lacks and one behind the converged commit are refused {#deployment/FR-12260/S3}
- **GIVEN** requests that name a commit only a lane branch holds, the commit before the converged one, and shell text
- **WHEN** the unit takes each
- **THEN** each run exits 1, no play runs, the two shas have a red row, and the text is not run

#### Scenario: a failed play is red and the next landing starts from the same commit {#deployment/FR-12260/S4}
- **GIVEN** a landed role change whose play fails, and a later landing that changes only `lib/`
- **WHEN** the unit takes both, one after the other
- **THEN** the first run exits 1 with a red row that names the failure, and the second runs the play

#### Scenario: a landing during the play costs one more run at the newest commit {#deployment/FR-12260/S5}
- **GIVEN** a play during which a newer sha is requested
- **WHEN** the play ends
- **THEN** the same unit run converges to the newer sha

#### Scenario: a pusher who may not write the request asks for nothing {#deployment/FR-12260/S6}
- **GIVEN** a push to that mirror's main by an account that may not write the request directory
- **WHEN** the hook runs
- **THEN** the push is accepted and no request exists
