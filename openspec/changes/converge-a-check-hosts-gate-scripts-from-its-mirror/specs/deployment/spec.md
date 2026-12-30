## MODIFIED Requirements

### Requirement: `deployment/FR-12260` - a loop host converges itself from the landed main of the mirror it names

When `lagrange_loop_self_converge` names a mirror row, the post-receive hook of that mirror SHALL write the sha a push moved `main` to into the request directory, which only the loop owner may write, and SHALL write nothing for a pusher who may not. A root oneshot unit SHALL take the newest request and SHALL refuse a sha the mirror's `main` does not hold, one that does not descend from the commit the host was last converged to, and a request that is no hex sha. When nothing that the landed commit's `packages/lagrange_host/priv/ansible/converge.paths` names differs between the two commits, it SHALL move the `commit` line of the host's source record and, on a host whose tags hold `loop_host`, SHALL run only the tasks of the kept play that bring the steward's own checkout to the landed commit and compile it, because the steward runs from that code. Otherwise it SHALL run the play an operator's converge left on the host, with those paths of the landed commit and the tags of `lagrange_loop_self_converge_tags`, by default `base` and `loop_host`. A commit without `converge.paths` SHALL be refused. Each accepted or refused sha SHALL end in one `converge` verdict row. A refusal or a failed play SHALL be red and SHALL fail the unit, and the converged commit SHALL stay as it was. A request written during a run SHALL cost one more run, at the newest sha.

#### Scenario: a landed role runs the kept play with the roles of that commit {#deployment/FR-12260/S1}
- **GIVEN** a host converged to the first commit of its mirror's main, and a landed commit that changes a role file
- **WHEN** the unit takes the request
- **THEN** the play runs once in the kept directory with that commit's roles, the row is green, the converged commit is the landed one, and nothing else of the commit is on the host

#### Scenario: a landing that changes no role moves the source record alone {#deployment/FR-12260/S2}
- **GIVEN** the same host and a landed commit that changes only `lib/`
- **WHEN** the unit takes the request
- **THEN** the only play is that of the steward's checkout, the `commit` line of the source record names the landed commit, and the row is green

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

#### Scenario: a host that names other tags plays those alone {#deployment/FR-12260/S7}
- **GIVEN** the same host with the tags `lane_gate` and a landed role change
- **WHEN** the unit takes the request
- **THEN** the play runs with `--tags lane_gate`

#### Scenario: the landed list says what a converge writes {#deployment/FR-12260/S8}
- **GIVEN** a host with the tags `lane_gate`, a landed `converge.paths` that names `lib` alone, a later landing under `lib`, and a third with an empty list
- **WHEN** the unit takes each
- **THEN** the first runs no play and moves the source record, the second runs one, and the third is refused with a red row that names the list

### Requirement: `deployment/FR-12261` - an operator's converge leaves on the host what its self converge runs from

With `lagrange_loop_self_converge` set, the `loop_host` role SHALL leave, owned by root, the play's directory with its inventory and collections, the values the caller passed beside the inventory, the helper and its two units, with the path unit enabled and the service unit naming the tags of `lagrange_loop_self_converge_tags`. A self converge SHALL copy no play over the one it runs from. With the name empty, which is the default, the role SHALL stop and disable the path unit, and the hook SHALL write no request.

#### Scenario: the converge leaves the play, its values and the units {#deployment/FR-12261/S1}
- **GIVEN** a host repository that names the mirror
- **WHEN** the role's tasks run
- **THEN** the play, its values and both units are on the host, the path unit is enabled, a push to the named mirror's main writes the request, and a push to another mirror writes none

#### Scenario: an empty name stops the act {#deployment/FR-12261/S2}
- **GIVEN** the default
- **WHEN** the role's tasks run
- **THEN** the path unit is disabled and a push writes no request

#### Scenario: a host that only checks gets the same unit {#deployment/FR-12261/S3}
- **GIVEN** a host with `lagrange_loop_self_converge_tags: lane_gate`
- **WHEN** the role's tasks run
- **THEN** the same helper and units are on the host, the service unit names `lane_gate`, and a host without the setting names `base,loop_host`

## ADDED Requirements

### Requirement: `deployment/FR-12270` - a converge replaces a gate script by a rename

The `loop_host` role SHALL install every script of the tag `lane_gate` by writing a new file and renaming it over the old one, so a gate run that has started one of them SHALL end on the text it started with.

#### Scenario: a run in progress ends on the text it started with {#deployment/FR-12270/S1}
- **GIVEN** one run of each gate script, each stopped in the middle
- **WHEN** the role installs new texts over them and the runs go on
- **THEN** each run prints what its old text prints, and each path holds the new text

#### Scenario: no gate script is written in place {#deployment/FR-12270/S2}
- **GIVEN** the role's tasks of the tag `lane_gate`
- **WHEN** they are read
- **THEN** none of the copies asks for unsafe writes
