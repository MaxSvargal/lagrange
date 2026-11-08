## MODIFIED Requirements

### Requirement: `deployment/FR-262` - the mirror hook records a request and the prepush account proves it

For the repository marked `prepush: true`, the `post-receive` hook of `deployment/FR-258` SHALL, for each push of `refs/heads/main` that is not a deletion, write the pushed sha to `lagrange-green-request` in the mirror through a temporary file moved into place, group-writable, and SHALL start no process and call no other account. When the write fails it SHALL write `<sha><TAB>request not written: <reason>` to `lagrange-green-failed` and still exit 0. The loop_host play SHALL install for the prepush account a `systemd --user` `lagrange-green.path` unit with `PathChanged` on the request, enabled, and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>` with the sha read from the request. A second converge SHALL change nothing. This replaces how `deployment/FR-258` starts `lagrange-green`; the proof itself is unchanged. When `lagrange-prepush` refuses the start because every seat is busy, `lagrange-green` SHALL wait for a running prepush the refusal names and start again from the mirror's current `main` tip; any other refusal SHALL write the marker. A running proof SHALL never be cancelled by `lagrange-green`; it runs to its end and a pass moves `green` to the sha it proved. When a proof ends, `lagrange-green` SHALL read the mirror's `main` and, when that tip is not the sha just proved and has no verdict, prove it next and skip every sha between, without waiting for another request; this holds after a failed proof too, which writes its marker first. After taking the mirror lock, `lagrange-green` SHALL exit 0 without proving when `green` equals or descends from the sha, or `lagrange-green-failed` names the same sha; a different sha SHALL still be proved.

#### Scenario: a proof runs to its end while main moves {#deployment/FR-262/S6}
- **GIVEN** `lagrange-green` is waiting on a proof of a main sha
- **WHEN** the mirror's `main` becomes a descendant of that sha before the proof ends
- **THEN** the proof is not cancelled, and when it passes `green` moves to that sha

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
