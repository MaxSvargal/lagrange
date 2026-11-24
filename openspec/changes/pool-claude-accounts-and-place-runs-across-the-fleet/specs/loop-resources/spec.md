## ADDED Requirements

### Requirement: `coding-loop/FR-841` - the Claude accounts are one fleet pool with fleet-wide limit holds and per-host sign-in holds

When the fleet file lists `accounts:`, the converge SHALL derive each host's `lagrange_loop_claude_accounts` from the accounts the host row says are signed in there. A limit refusal of an account on any host SHALL place its hold in the canonical loop store, and every host's take SHALL skip the account until the hold's `until`. A not-signed-in stream on host H SHALL place a hold on that account for H only. No step SHALL read, copy or write a credential file or token.

#### Scenario: a limit on one host holds the account everywhere {#coding-loop/FR-841/S1}
- **GIVEN** account `a` signed in on hosts `h1` and `h2`, and account `b` on `h2`
- **WHEN** a turn of `a` on `h1` ends with a rate-limit refusal until 14:00, and a turn is then taken for a run placed on `h2` at 13:00
- **THEN** the take answers `b`, and at 14:01 it may answer `a`

#### Scenario: a sign-in loss on one host holds only that host {#coding-loop/FR-841/S2}
- **GIVEN** account `a` signed in on `h1` and `h2`
- **WHEN** a turn of `a` on `h1` ends not signed in
- **THEN** a take on `h2` may answer `a`, a take on `h1` skips `a`, and the hold names `h1` and the sign-in command for `a` there

### Requirement: `coding-loop/FR-842` - an account's turns are a fleet count

Before it takes an account, the dispatcher SHALL count the account's live turns over every host. For an account another dispatcher also uses, it SHALL read that dispatcher's live count per account, and SHALL count a read older than 60 s or a failed read as the account's whole `turns`.

#### Scenario: turns on two hosts share one count {#coding-loop/FR-842/S1}
- **GIVEN** account `a` with `turns: 3`, 2 live turns of `a` on `h1` and 1 on `h2`
- **WHEN** a turn is taken
- **THEN** `a` is not taken

#### Scenario: a stale peer count is full {#coding-loop/FR-842/S2}
- **GIVEN** account `a` with `turns: 3`, no local live turn, and a peer dispatcher whose count of `a` was read 90 s ago
- **WHEN** a turn is taken
- **THEN** `a` is not taken
