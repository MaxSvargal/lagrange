## ADDED Requirements

### Requirement: `deployment/FR-360` - every repository marked prepush gets its own seats

The `loop_host` role SHALL give each repository row with `prepush: true`
its own prepush settings, clones and seats, however many such rows an
account holds, and `lagrange-prepush` SHALL take the repository as its first
argument. A seat SHALL be prepared at the start of each run with the row's
`assets:` steps, so a run never starts on a seat that lacks them.

#### Scenario: two products in one account {#deployment/FR-360/S1}
- **GIVEN** an account with rows `lagrange` and `resher`, both `prepush: true`
- **WHEN** the role renders the account
- **THEN** each repository has its own settings file and two seat clones, and `lagrange-prepush resher main SHA` uses RESHER's

#### Scenario: a seat without its browser {#deployment/FR-360/S2}
- **GIVEN** a RESHER seat whose browser cache is empty
- **WHEN** a RESHER prepush starts on it
- **THEN** the seat's `assets:` steps run before `mix prepush`, and the browser tier finds its browser

### Requirement: `deployment/FR-361` - a product's prepush runs in the queue and records its pass

`lagrange-prepush REPO BRANCH SHA` SHALL enqueue the run in the host's
heavy-run queue, run it in `prepush.slice`, run the product's prepush alias
through the gate wrapper so a green run records its pass for the commit, and
write the run's verdict row. A run refused for want of a seat SHALL be
queued, not refused.

#### Scenario: RESHER beside a rehearsal {#deployment/FR-361/S1}
- **GIVEN** a host whose seats are held by a Lagrange rehearsal
- **WHEN** `lagrange-prepush resher main SHA` runs
- **THEN** it prints a queue id, starts when a seat frees, runs in `prepush.slice`, and on green the pass for SHA is recorded and a green verdict row exists

#### Scenario: a product red {#deployment/FR-361/S2}
- **GIVEN** a RESHER prepush that fails in its browser tier
- **WHEN** it ends
- **THEN** no pass is recorded and a red verdict row names the failed step
