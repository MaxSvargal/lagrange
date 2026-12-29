## ADDED Requirements

### Requirement: `coding-loop/FR-625` - the watch raises an `after_green_main` pin once its dependency's target moves past it

At each tick, after the base is read (`coding-loop/FR-319`), for each pin
of its repository whose raise mode in the estate is `after_green_main`, the watch
SHALL read the dependency's target of `platform/FR-317` with one fetch of
that ref. When the target is a descendant of the pinned commit and not
the pinned commit itself, no raise of that dependency runs, no open
`pin-raise:DEP` item names the target, and no lane branch for the target
exists locally or under the intake prefix, the watch SHALL start `mix
lagrange.loop raise DEP --to TARGET` in its own unit and SHALL NOT wait
for it. It SHALL start at most one raise per dependency at a time; a
target that moves while a raise runs SHALL be raised at the first tick
after that raise ends, and the targets between SHALL NOT be raised. A
target that equals the pin, is not its descendant, or failed to be read
SHALL start nothing; a failed read SHALL be one reason in the tick, and
the watch SHALL keep ticking. A repository the estate does not name, or a
pin with no raise mode, SHALL start nothing.

#### Scenario: a moved green starts one raise {#coding-loop/FR-625/S1}
- **GIVEN** a fixture checkout whose base pins commit A of a bare fixture dependency, an estate that marks that pin `after_green_main`, the dependency's `green` at G, a descendant of A, and a stub unit starter
- **WHEN** the watch ticks, and ticks again while the started raise still runs
- **THEN** the first tick starts one unit running `mix lagrange.loop raise dep --to G`, and the second tick starts none

#### Scenario: a red target is not raised again and the next one is {#coding-loop/FR-625/S2}
- **GIVEN** the checkout of S1 with an open `pin-raise:dep` item naming G and no raise running
- **WHEN** the watch ticks, `green` then moves to G2, a descendant of G, and the watch ticks again
- **THEN** the first tick starts nothing, and the second starts one raise to G2

#### Scenario: a target that moved during a raise is raised once after it {#coding-loop/FR-625/S3}
- **GIVEN** the checkout of S1 with a raise to G running, and `green` moved to G2 and then to G3
- **WHEN** the raise ends red and the watch ticks
- **THEN** one raise to G3 starts, and none to G2

#### Scenario: nothing to raise, or a failed read {#coding-loop/FR-625/S4}
- **GIVEN** the checkout of S1, once with `green` at A, once with `green` at a commit that is not a descendant of A, and once with a dependency mirror that cannot be fetched
- **WHEN** the watch ticks in each case
- **THEN** no unit starts; in the third case the tick holds one reason naming the dependency and the fetch error, and the watch keeps ticking

### Requirement: `coding-loop/FR-626` - a manual pin is reported with its lag and never raised

For a pin whose raise mode in the estate is `manual`, the watch SHALL
start no raise. `mix lagrange.loop status` SHALL print, for each pin the
estate declares for its repository whatever its mode, one line `pin DEP:
SHORT, N commits behind TARGET_REF SHORT_TARGET (MODE)`, or `pin DEP:
SHORT, at TARGET_REF (MODE)` when the pin is the target, with the state of
a running raise or the step an open `pin-raise:DEP` item names, and `--json`
SHALL hold the same fields under `pins`. N SHALL be counted from the last
fetch of the target, which the line SHALL date, and a pin whose target was
never read SHALL say so in place of N.

#### Scenario: a manual pin behind green {#coding-loop/FR-626/S1}
- **GIVEN** a fixture checkout pinning commit A of a fixture dependency whose `green` is 3 commits ahead of A, and an estate that marks the pin `manual`
- **WHEN** the watch ticks twice and `mix lagrange.loop status` runs
- **THEN** no raise unit started, and status prints `pin dep:`, A's short sha, `3 commits behind green` and `(manual)`

#### Scenario: the JSON status holds the pins {#coding-loop/FR-626/S2}
- **GIVEN** the checkout of S1 with a second pin marked `after_green_main` whose last raise failed at `precommit`
- **WHEN** `mix lagrange.loop status --json` runs
- **THEN** `pins` holds both, each with its dependency, pinned commit, target ref and commit, commits behind, mode and fetch time, and the `after_green_main` pin names the failed step `precommit`

### Requirement: `coding-loop/FR-10014` - an `after_main` pin follows its dependency's main on every move and lands on compile

The estate SHALL accept the raise mode `after_main`. For a pin whose mode is `after_main`, the target of
`platform/FR-317` and `coding-loop/FR-625` SHALL be the `main` of the dependency's mirror on every move, never its
`green`, and the watch SHALL start its raise as `coding-loop/FR-625` says. The raise lane of such a pin SHALL run the
steps `raise`, `deps.get`, `compile` and `land`, and no precommit: `land` SHALL commit the lane once with the
`Pin-Raise:` trailer and push it onto the consumer's base branch on `origin`, leased on the base commit it was cut
from, with no train, land queue, intake branch or heavy check before it; a lease that fails because the base moved
SHALL fail the step and keep the `pin-raise:DEP` item, and the next tick raises again. The consumer's own precommit,
prepush and full suite SHALL run after the landing, never before it. The watch tick that next reads the base SHALL
move the loop checkout and its services onto the raised pin and restart the watch (`coding-loop/FR-319`,
`coding-loop/FR-569`).

#### Scenario: an after_main raise lands on compile {#coding-loop/FR-10014/S1}
- **GIVEN** a fixture consumer with a bare mirror whose `main` pins commit A of a bare fixture dependency, the estate marking the pin `after_main`, the dependency's `main` at M, a descendant of A, its `green` at A, intake prefix `train/`, a stub compile that exits 0 and a stub precommit that exits 1
- **WHEN** `mix lagrange.loop raise dep` runs in the consumer
- **THEN** the consumer's mirror's `main` gained one commit whose `mix.exs` and `mix.lock` pin M with `Pin-Raise: dep A..M`, the steps are `raise`, `deps.get`, `compile` and `land`, no precommit ran, and the mirror holds no `train/` branch

#### Scenario: an after_main raise that does not compile keeps the pin {#coding-loop/FR-10014/S2}
- **GIVEN** the consumer of S1 and a stub compile that exits 1
- **WHEN** the raise runs
- **THEN** the mirror's `main` is unchanged and one `pin-raise:dep` item names M and step `compile`

#### Scenario: the watch raises an after_main pin to main, not green {#coding-loop/FR-10014/S3}
- **GIVEN** the checkout of `coding-loop/FR-625/S1` with the pin marked `after_main`, the dependency's `green` at G and `main` at M, a descendant of G
- **WHEN** the watch ticks
- **THEN** one unit starts running `mix lagrange.loop raise dep --to M`

### Requirement: `coding-loop/FR-10015` - a pin behind its target for over an hour alerts

Each pin line of `coding-loop/FR-626` SHALL say how long the pin has been behind its target, counted from the
committer time of the oldest target commit the pin lacks, as `behind for AGE`, and `--json` SHALL hold it as
`behind_s`. For a pin whose mode is not `manual` and that has been behind its target for over one hour, the watch
SHALL keep one open `pin-lag:DEP` alert item for the orchestrator naming the pin, the target, the commits behind and
the age, announced once, and SHALL close it when the pin reaches its target or is behind for an hour or less.

#### Scenario: a pin behind for two hours alerts {#coding-loop/FR-10015/S1}
- **GIVEN** the checkout of `coding-loop/FR-625/S1` whose pin A is behind `main` M by commits the oldest of which was committed two hours ago, the pin marked `after_main`
- **WHEN** the watch ticks and `mix lagrange.loop status` runs
- **THEN** one `pin-lag:dep` item is open naming A, M and `2 h`, and the status line holds `behind for 2 h`

#### Scenario: a fresh lag or a raised pin closes nothing open {#coding-loop/FR-10015/S2}
- **GIVEN** the checkout of S1, once with the oldest missing commit committed 20 minutes ago, and once with the pin raised to M after the item of S1 opened
- **WHEN** the watch ticks
- **THEN** no `pin-lag:dep` item is open in either case
