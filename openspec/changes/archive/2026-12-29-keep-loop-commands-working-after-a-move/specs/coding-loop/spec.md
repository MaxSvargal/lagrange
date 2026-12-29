## ADDED Requirements

### Requirement: `coding-loop/FR-12294` - a loop command works in a checkout that moved past its build

On a loop host, a `mix lagrange.loop` command that runs in a checkout whose build is of another commit or another `mix.lock` SHALL run on the build there is, without Mix's dependency check. Every other command SHALL keep that check. While the base waits for the build of another `mix.lock`, no step of the watch SHALL move the checkout to it. The line that says an answer is queued for a slot SHALL first name why the run's last delivery failed, when that was not a want of slots.

#### Scenario: a loop command in a checkout past its build {#coding-loop/FR-12294/S1}
- **GIVEN** a checkout with a build stamped with its commit and lock, run on the host itself
- **WHEN** the commit or the lock moves and a person runs `mix lagrange.loop answer`, then `mix test`
- **THEN** the answer runs past the dependency check, and the test runs with it

#### Scenario: the checkout stays while its next build is made {#coding-loop/FR-12294/S2}
- **GIVEN** a landing of loop code that changes `mix.lock`, followed on `origin/green`
- **WHEN** the watch ticks while the build of the new lock is being made
- **THEN** the checkout stays at its commit

#### Scenario: a queued answer names why the last delivery failed {#coding-loop/FR-12294/S3}
- **GIVEN** a run whose last delivery failed for a reason that is not a want of slots, and every slot of the host taken
- **WHEN** a person answers the run
- **THEN** the line that says the answer is queued names that reason before the limit
