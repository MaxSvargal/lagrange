## ADDED Requirements

### Requirement: `coding-loop/FR-2768` - a command refuses to commit in a watch's repository root

The watch SHALL, when it starts its ticks, set `lagrange.watchRoot = true` in the git config of
its repository root. `mix lagrange.loop hold`, `unhold` and `approve` SHALL, before they decide or
write anything, refuse when the invoking checkout's `lagrange.watchRoot` is `true` or cannot be
read as a boolean, naming the checkout and that the commit belongs in a work checkout pushed to
the mirror, and SHALL commit nothing. A checkout without the key SHALL commit as before.

#### Scenario: a watch's repository root refuses a hold, an unhold and an approval {#coding-loop/FR-2768/S1}
- **GIVEN** a checkout whose `lagrange.watchRoot` is `true` and an open change `c`
- **WHEN** `hold`, `unhold` and `approve` of `c` run in it
- **THEN** each is refused naming the checkout and a work checkout pushed to the mirror, `HEAD` is unchanged and the work tree is clean

#### Scenario: an unreadable mark refuses, no mark commits {#coding-loop/FR-2768/S2}
- **GIVEN** a checkout whose `lagrange.watchRoot` is `maybe`
- **WHEN** `hold` runs in it, and again once the key is unset
- **THEN** the first is refused naming the unreadable key and commits nothing, and the second commits the hold
