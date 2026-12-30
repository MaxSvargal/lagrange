## ADDED Requirements

### Requirement: `coding-loop/FR-1644` - a heal on a host whose landings do not push asks once instead of rebuilding

When the loop settings do not set `push: true`, the watch SHALL NOT rebuild a diverged base that `coding-loop/FR-881` would heal. It SHALL keep the base and open one item `heal_unpushed:BASE` for the person that names the setting `loop: [push:]` and each local-only commit, SHALL NOT open it again while it is open, and SHALL close it when the base no longer diverges or `push: true` is set.

#### Scenario: a host without push keeps the base and asks once {#coding-loop/FR-1644/S1}
- **GIVEN** a loop checkout whose settings have no `push:`, and a local main one runner commit ahead of a moved upstream
- **WHEN** the watch ticks twice
- **THEN** the base is unchanged, no `heal/*` branch, `refs/loop/diverged/*` ref or queue entry exists, and exactly one open item `heal_unpushed:main` names `push:` and the commit

#### Scenario: a host with push heals as before {#coding-loop/FR-1644/S2}
- **GIVEN** the same checkout with `push: true`
- **WHEN** the watch ticks
- **THEN** the base is healed as `coding-loop/FR-881` says and no `heal_unpushed:` item is open

### Requirement: `coding-loop/FR-1645` - the runner's commits carry a run trailer and the heal requires it

Every commit the runner makes with `Git.runner_env/0` SHALL carry the trailer `Loop-Run: RUN_ID`. The heal SHALL count a local-only non-merge commit as the runner's only when it carries that trailer as well as meeting `coding-loop/FR-881`'s tests. Every commit the watch makes itself outside a run (the pin bump and any other) SHALL carry `Loop-Run: watch`, and the heal SHALL count such a commit as the runner's without a `Change:` trailer.

#### Scenario: a person commit as the runner's git user is not healed {#coding-loop/FR-1645/S1}
- **GIVEN** a local main ahead of a moved upstream by one commit with the checkout's `user.email`, a `Change:` trailer and no `Loop-Run:` trailer
- **WHEN** the watch ticks with `push: true`
- **THEN** the base is kept and the person's `diverged:main` item names the commit

#### Scenario: a task commit carries the run trailer {#coding-loop/FR-1645/S2}
- **GIVEN** a run with id R that closes a task
- **WHEN** the runner commits the task
- **THEN** the commit's trailers hold `Loop-Run: R`

#### Scenario: a watch commit is the runner's own {#coding-loop/FR-1645/S3}
- **GIVEN** a local main ahead of a moved upstream by a task commit with `Loop-Run: R` and a pin bump the watch committed, which carries `Loop-Run: watch` and no `Change:`
- **WHEN** the watch ticks with `push: true`
- **THEN** the base is healed onto the upstream and no `diverged:main` item is open
