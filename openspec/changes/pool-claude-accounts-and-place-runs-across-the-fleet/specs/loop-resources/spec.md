## ADDED Requirements

### Requirement: `coding-loop/FR-841` - the Claude accounts are one fleet pool with fleet-wide limit holds, per-host sign-in holds and recorded exceptions

When the fleet file lists `accounts:`, the converge SHALL derive each host's `lagrange_loop_claude_accounts` from the accounts its harness row says are signed in there. A limit refusal of an account on any host SHALL place its hold in the canonical loop store, and every host's take SHALL skip the account until the hold's `until`. A not-signed-in stream on host H SHALL place a hold on that account for H only. A take for a product SHALL skip an account whose `home` host lists that product in `never:`, unless an `exceptions:` entry names that product and account, its `until` date has not passed and the account's live turns of that product are under half the account's `turns` (rounded down, at least 1); a turn taken under an entry SHALL record the entry in its event. No step SHALL read, copy or write a credential file or token.

#### Scenario: a limit on one host holds the account everywhere {#coding-loop/FR-841/S1}
- **GIVEN** account `a` signed in on hosts `h1` and `h2`, and account `b` on `h2`
- **WHEN** a turn of `a` on `h1` ends with a rate-limit refusal until 14:00, and a turn is then taken on `h2` at 13:00
- **THEN** the take answers `b`, and at 14:01 it may answer `a`

#### Scenario: a sign-in loss on one host holds only that host {#coding-loop/FR-841/S2}
- **GIVEN** account `a` signed in on `h1` and `h2`
- **WHEN** a turn of `a` on `h1` ends not signed in
- **THEN** a take on `h2` may answer `a`, a take on `h1` skips `a`, and the hold names `h1` and the sign-in command for `a` there

#### Scenario: a recorded exception lets a product borrow an account {#coding-loop/FR-841/S3}
- **GIVEN** account `d` with `home: "dev1"`, `dev1` with `never: ["axonn"]`, `d` signed in on host `h3`, and a take for an `axonn` run on `h3`
- **WHEN** the take runs once with no `exceptions:` entry and once with the entry `%{product: "axonn", account: "d", since: "2026-11-24", until: "2026-12-31", by: "owner"}`
- **THEN** the first skips `d` naming `never:` on `dev1`, and the second answers `d` and the turn's event carries the entry

#### Scenario: an expired or full exception does not lend the account {#coding-loop/FR-841/S4}
- **GIVEN** the setup of S3 with the entry, account `d` with `turns: 4`, and a take for an `axonn` run on `h3`
- **WHEN** the take runs once on 2027-01-02, after `until`, and once on 2026-12-01 with 2 live `axonn` turns of `d`
- **THEN** both skip `d`, the first naming the expired entry and the second naming the cap of 2

### Requirement: `coding-loop/FR-842` - an account's turns are a fleet count

Before it takes an account, a harness SHALL count the account's live turns over every harness host. For an account another harness also uses, it SHALL read that harness's live count per account, and SHALL count a read older than 60 s or a failed read as the account's whole `turns`.

#### Scenario: turns on two hosts share one count {#coding-loop/FR-842/S1}
- **GIVEN** account `a` with `turns: 3`, 2 live turns of `a` on `h1` and 1 on `h2`
- **WHEN** a turn is taken
- **THEN** `a` is not taken

#### Scenario: a stale peer count is full {#coding-loop/FR-842/S2}
- **GIVEN** account `a` with `turns: 3`, no local live turn, and a peer harness whose count of `a` was read 90 s ago
- **WHEN** a turn is taken
- **THEN** `a` is not taken
