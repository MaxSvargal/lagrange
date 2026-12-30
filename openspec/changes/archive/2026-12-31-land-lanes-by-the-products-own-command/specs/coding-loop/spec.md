## ADDED Requirements

### Requirement: `coding-loop/FR-12438` - the steward lands lanes in one batch by the command the repository has

An act pass of the steward SHALL land the finished lanes and the offered tips of working lanes (`coding-loop/FR-12414`) by one command, at most four of them in one pass and the finished ones first. The command SHALL be `mix lagrange.ship` where the repository holds it, else `mix gatehouse.hotfix.land` with the remote `origin`, run in a worktree of its own that the pass removes, so the checkout of the steward stays as it is. The pass SHALL read from the output, for each lane, whether it landed, conflicted or was red, and SHALL treat a lane left out of a batch as refused while the others count as landed. WHEN the landing ends because another landing holds the repository or a check host has no room, the pass SHALL record nothing for the lanes it did not land, so the next pass offers them again. The mix of a loop host SHALL run both landing commands on the host itself, never on a check seat, whose clone cannot push.

#### Scenario: one landing takes the finished and the working lanes {#coding-loop/FR-12438/S1}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the steward passes and the landing reports the first as merged and landed and the second as conflicting
- **THEN** one landing was run for both, the finished lane's report ends with `LANDED` and the commit, and the working lane's tip is recorded as refused with the conflicting paths

#### Scenario: a busy host refuses no lane {#coding-loop/FR-12438/S2}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the landing ends because the host is busy, and the steward passes again
- **THEN** neither lane's report or offer changed after the first pass, no item was opened, and the second pass lands both

#### Scenario: a product lands by the platform's command {#coding-loop/FR-12438/S3}
- **GIVEN** a repository without `lagrange.ship`
- **WHEN** the steward lands two refs there
- **THEN** `mix gatehouse.hotfix.land --remote origin` runs once with both refs in a detached worktree at `origin/main`, which is gone afterwards, and the checkout of the steward is unchanged

#### Scenario: a landing runs on the loop host {#coding-loop/FR-12438/S4}
- **GIVEN** a loop host with a check seat
- **WHEN** `mix gatehouse.hotfix.land` or `mix lagrange.ship` is run there
- **THEN** the seat compiles the tree and the command runs on the host on that build
