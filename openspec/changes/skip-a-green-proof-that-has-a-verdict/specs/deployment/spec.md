## MODIFIED Requirements

### Requirement: `deployment/FR-262` - the mirror hook records a request and the prepush account proves it

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror through a temporary file moved into place, group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the prepush account a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. While a proof runs, `lagrange-green` SHALL check the mirror's `main` at an interval (30 seconds unless `LAGRANGE_GREEN_SUPERSEDE_POLL` sets it) and, when `main` is a strict descendant of the sha being proven, SHALL cancel that proof with `lagrange-prepush --cancel`, write no marker, move no `green` and exit 0 so the service proves the new request. After taking the mirror lock, `lagrange-green` SHALL exit 0 without proving when `green` equals or descends from the sha, or `lagrange-green-failed` names the same sha; a different sha SHALL still be proved.

#### Scenario: a push by another user writes the request and starts nothing {#deployment/FR-262/S1}
- **GIVEN** the converged mirror and a pusher who is not the prepush account
- **WHEN** `main` is pushed, and separately another branch
- **THEN** `lagrange-green-request` holds the sha, is group-writable, and no proof process starts, no `green` moves and no marker is written; the other branch writes no request

#### Scenario: a request that cannot be written is recorded {#deployment/FR-262/S2}
- **GIVEN** the move of the request into place fails
- **WHEN** `main` is pushed
- **THEN** the push succeeds, no request or temporary file remains, and `lagrange-green-failed` holds the sha and the reason

#### Scenario: the converge installs and enables the units {#deployment/FR-262/S3}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green.path` watches the mirror's request, `lagrange-green.service` is a oneshot naming the helper, the mirror and the prepush helper, the path unit is linked into `paths.target.wants`, and the second converge reports no change

#### Scenario: a push during a running proof is proven after it {#deployment/FR-262/S4}
- **GIVEN** `lagrange-green.service` is running a proof
- **WHEN** a push of `main` rewrites the request to a new sha before the proof ends
- **THEN** the service proves the new sha before it exits, and exits when the request equals the sha it last proved

#### Scenario: a start refused for busy seats waits and starts again {#deployment/FR-262/S5}
- **GIVEN** every seat of the prepush account is busy with a running proof
- **WHEN** `lagrange-green` starts a proof and the start is refused for busy seats
- **THEN** it waits for the running proof, starts again, moves `green` to the tip and writes no marker; a refusal for any other reason writes the marker and waits for nothing

#### Scenario: a newer main cancels the running green proof {#deployment/FR-262/S6}
- **GIVEN** `lagrange-green` is waiting on a proof of a main sha
- **WHEN** the mirror's `main` becomes a strict descendant of that sha
- **THEN** the proof is cancelled, no marker is written and `lagrange-green` exits 0; a `main` unchanged until the end proves as before, and a `main` moved to a non-descendant does not cancel

#### Scenario: a sha with a verdict is not proved again {#deployment/FR-262/S7}
- **GIVEN** another account's run already failed a main sha, or moved `green` to or past it
- **WHEN** this account's `lagrange-green` takes the lock for the same sha
- **THEN** it starts no proof, leaves the marker and `green` as they are and exits 0; a newer sha is proved
