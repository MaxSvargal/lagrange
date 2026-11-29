## ADDED Requirements

### Requirement: `coding-loop/FR-966` - a landing of loop code moves the loop's checkout and units onto it between turns

At a watch tick, when the land log holds a landed commit the loop's
checkout lacks whose diff touches a path of `loop: [code_paths:]`
(default `packages/lagrange_loop/**`, `packages/gatehouse/**`,
`packages/gatehouse_openspec/**` and `mix.lock`), and the checkout's
followed branch holds that commit, the watch SHALL wait until no turn
runs in the loop's units, then fast-forward the clean checkout to the
followed branch, run the compile step of `mix lagrange.loop setup`, and
on its success run `systemctl --user daemon-reload` and `restart` of the
loop's units from a transient `systemd-run --user` unit, recording one
`code_follow` event with the old and new head and the result. A failed
compile SHALL restart nothing and open one item `code-follow:PATH`. A
checkout with uncommitted changes, or whose head is not an ancestor of
the followed branch, SHALL NOT be moved and SHALL open the same item
naming its state. A landing that touches no code path SHALL move nothing.

#### Scenario: a landing of loop code is followed after the turn {#coding-loop/FR-966/S1}
- **GIVEN** a fixture loop checkout at A, a followed branch at B holding a landed commit that touches `packages/lagrange_loop/lib/x.ex`, and one live turn
- **WHEN** a tick runs, the turn ends, and the next tick runs
- **THEN** the first tick moves nothing, the second fast-forwards the checkout to B, runs the compile, restarts the units through a recorded `systemd-run --user` call, and records one `code_follow` event naming A and B

#### Scenario: a landing that touches no loop code moves nothing {#coding-loop/FR-966/S2}
- **GIVEN** a landed commit that touches only `docs/a.md`
- **WHEN** a tick runs with no turn live
- **THEN** the checkout stays at its head and no unit is restarted

#### Scenario: a dirty checkout is kept and named {#coding-loop/FR-966/S3}
- **GIVEN** a landing of loop code and a checkout with an uncommitted change
- **WHEN** a tick runs
- **THEN** the checkout is unchanged and one item `code-follow:` with its path names the uncommitted change

#### Scenario: a failed compile restarts nothing {#coding-loop/FR-966/S4}
- **GIVEN** a landing of loop code whose compile fails in the fixture
- **WHEN** a tick runs with no turn live
- **THEN** no unit is restarted and one item `code-follow:` names the compile failure

### Requirement: `coding-loop/FR-967` - the status shows each loop checkout's lag

`mix lagrange.loop status` SHALL print, for each loop checkout, one line
`checkout: N commits, H h behind BRANCH (M of loop code)`, where N counts
the commits of the followed branch the checkout lacks, M those that touch
`code_paths:`, and H the hours since the commit time of the oldest of
them. The daily metrics SHALL carry `checkout_lag_commits` and
`checkout_lag_hours`. When commits of loop code have been missing for more
than 6 hours, the watch SHALL keep one item `checkout-lag:PATH`, closed at
the first tick whose M is 0.

#### Scenario: the lag line counts commits and hours {#coding-loop/FR-967/S1}
- **GIVEN** a fixture checkout three commits behind its followed branch, one of them touching `packages/lagrange_loop/lib/x.ex`, the oldest committed 7 hours ago
- **WHEN** `status` runs
- **THEN** it prints `checkout: 3 commits, 7 h behind` with the branch and `(1 of loop code)`, and the watch holds one `checkout-lag:` item

#### Scenario: no lag, no item {#coding-loop/FR-967/S2}
- **GIVEN** a checkout at its followed branch's head
- **WHEN** `status` and a tick run
- **THEN** it prints `checkout: 0 commits, 0 h behind` and no `checkout-lag:` item is open
