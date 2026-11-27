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
