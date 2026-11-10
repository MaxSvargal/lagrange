## MODIFIED Requirements

### Requirement: `deployment/FR-262` - the mirror hook records a request and the prepush account proves it

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror in place (an open, a write and a close on the existing path, which fires `PathChanged`), group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the prepush account a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request. The play SHALL also install a `lagrange-green.timer` user unit, enabled, that starts `lagrange-green.service` every 10 minutes, so a request the path unit missed is proved from the mirror's `main` tip without another push; a start with nothing to prove SHALL start no proof. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. A running proof SHALL never be cancelled by `lagrange-green`; it runs to its end and a pass moves `green` to the sha it proved. When a proof ends, `lagrange-green` SHALL read the mirror's `main` and, when that tip is not the sha just proved and has no verdict, prove it next and skip every sha between, without waiting for another request; this holds after a failed proof too, which writes its marker first. After taking the mirror lock, `lagrange-green` SHALL exit 0 without proving when `green` equals or descends from the sha, or `lagrange-green-failed` names the same sha; a different sha SHALL still be proved.

#### Scenario: a push by another user writes the request and starts nothing {#deployment/FR-262/S1}
- **GIVEN** the converged mirror and a pusher who is not the prepush account
- **WHEN** `main` is pushed, and separately another branch
- **THEN** `lagrange-green-request` holds the sha, is group-writable, and no proof process starts, no `green` moves and no marker is written; the other branch writes no request

#### Scenario: a request that cannot be written is recorded {#deployment/FR-262/S2}
- **GIVEN** writing the request fails
- **WHEN** `main` is pushed
- **THEN** the push succeeds, and `lagrange-green-failed` holds the sha and the reason

#### Scenario: the converge installs and enables the units {#deployment/FR-262/S3}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in
- **WHEN** the loop play converges, and then converges again
- **THEN** `lagrange-green.path` watches the mirror's request, `lagrange-green.service` is a oneshot naming the helper, the mirror and the prepush helper, the path unit is linked into `paths.target.wants`, the timer into `timers.target.wants`, and the second converge reports no change

#### Scenario: a push during a running proof is proven after it {#deployment/FR-262/S4}
- **GIVEN** `lagrange-green.service` is running a proof
- **WHEN** a push of `main` rewrites the request to a new sha before the proof ends
- **THEN** the service proves the new sha before it exits, and exits when the request equals the sha it last proved

#### Scenario: a start refused for busy seats waits and starts again {#deployment/FR-262/S5}
- **GIVEN** every seat of the prepush account is busy with a running proof
- **WHEN** `lagrange-green` starts a proof and the start is refused for busy seats
- **THEN** it waits for the running proof, starts again, moves `green` to the tip and writes no marker; a refusal for any other reason writes the marker and waits for nothing

#### Scenario: a main that moves during a running proof {#deployment/FR-262/S6}
- **GIVEN** `lagrange-green` is waiting on a proof of a main sha
- **WHEN** the mirror's `main` becomes a descendant of that sha before the proof ends
- **THEN** the proof is not cancelled, and when it passes `green` moves to that sha

#### Scenario: a sha with a verdict is not proved again {#deployment/FR-262/S7}
- **GIVEN** another account's run already failed a main sha, or moved `green` to or past it
- **WHEN** this account's `lagrange-green` takes the lock for the same sha
- **THEN** it starts no proof, leaves the marker and `green` as they are and exits 0; a newer sha is proved

#### Scenario: after a proof the newest main is proved and the shas between are not {#deployment/FR-262/S8}
- **GIVEN** `main` moved from A through B to C during the proof of A, and C has no verdict
- **WHEN** the proof of A ends
- **THEN** `lagrange-green` proves C in the same run, never proves B, and `green` ends at C

#### Scenario: green moves although main moves faster than a proof {#deployment/FR-262/S9}
- **GIVEN** `main` moves to a new sha before every proof ends, and the proofs are slow
- **WHEN** `lagrange-green` proves for several proofs in a row
- **THEN** `green` moves after each proof and no proof is cancelled

#### Scenario: a failed proof is followed by the newest main {#deployment/FR-262/S10}
- **GIVEN** `main` moved during a proof that then fails, and the new tip has no verdict
- **WHEN** the proof ends
- **THEN** the marker names the failed sha and `lagrange-green` proves the new tip in the same run without another push; when `main` is still the failed sha it proves nothing more and exits 1

#### Scenario: a request the path unit missed is proved by the timer {#deployment/FR-262/S11}
- **GIVEN** `lagrange-green-request` names a main sha that has no verdict and `lagrange-green.path` did not start the service
- **WHEN** `lagrange-green.service` is started again, as `lagrange-green.timer` does
- **THEN** it proves the mirror's `main` tip once and moves `green`; a further start proves nothing, and a start proves nothing when the marker names the tip or there is no request
