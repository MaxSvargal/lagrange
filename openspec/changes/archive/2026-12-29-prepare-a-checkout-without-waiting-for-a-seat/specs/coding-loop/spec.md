## ADDED Requirements

### Requirement: `coding-loop/FR-2128` - a checkout on a host whose mix is lagrange-mix is prepared without a mix command

When the `mix` a checkout's preparation would run resolves, through its links, to `lagrange-mix` (`coding-loop/FR-1919`), the preparation SHALL run no build: no `compile`, no `gatehouse.githooks`, none of the product's `prepare:` steps and no ready check (`coding-loop/FR-832`). It SHALL run `deps.get` alone, with the toolchain's mix (`coding-loop/FR-2236`), never the shim, offline first as `coding-loop/FR-448` says, so the checkout's `deps/` holds every dependency its `mix.lock` locks, a git dependency the seed lacks among them. A failed `deps.get` there SHALL be logged and SHALL NOT fail the preparation, since the seat builds. It SHALL be `:ok` and SHALL record its `prepared` event (`coding-loop/FR-451`) with `remote: true`. The seat that runs a later command SHALL refresh its own deps for that command's `mix.lock` (`deployment/FR-1619`). On a host whose `mix` is any other executable, the preparation SHALL run its steps and the ready check as before, and SHALL record `remote: false`. The test SHALL be the one `Lagrange.Loop.Gate` uses for its bundle route (`coding-loop/FR-764/S4`).

#### Scenario: a shim host prepares a checkout with deps.get alone {#coding-loop/FR-2128/S1}
- **GIVEN** a repository and a `mix` that is a link to a file named `lagrange-mix`
- **WHEN** a worktree is created and prepared with a stubbed mix runner
- **THEN** the runner gets `deps.get` alone, through the toolchain's mix, the result is `:ok`, and one `prepared` event holds `remote: true` and the wall of `deps.get` alone

#### Scenario: a shim host fetches a dependency its seed lacks and never fails on it {#coding-loop/FR-2128/S3}
- **GIVEN** a `mix` that is a link to `lagrange-mix` and a stubbed `deps.get` whose offline and online exits vary by row
- **WHEN** a checkout is prepared with and without a whole seed
- **THEN** with a seed one offline `deps.get` runs and an offline failure runs one online, without one only the online runs, the event records the hit or the miss, and every row is `:ok`

#### Scenario: a building host prepares and checks the checkout as before {#coding-loop/FR-2128/S2}
- **GIVEN** the same repository and a `mix` that is a link to a file named `mix-1.20`
- **WHEN** a worktree is created and prepared with the same runner
- **THEN** the runner gets `deps.get`, `compile`, `gatehouse.githooks` and `deps.loadpaths --no-compile` in that order, and the event holds `remote: false`

### Requirement: `coding-loop/FR-2129` - each preparation records the wall of each of its steps

The `prepared` event of `coding-loop/FR-451` SHALL hold `steps_ms`: for each mix command the preparation ran, its arguments joined by a space, mapped to its wall time in milliseconds, including a step that failed. The report SHALL hold `steps_median_ms`, each step's median wall (nearest rank) over the events that ran it, and `remote`, the count of events with `remote: true`. The CLI SHALL print `steps: median STEP S s, ...` in step-name order when any event holds a step, and `without a mix command: N`.

#### Scenario: a preparation records the wall of each step {#coding-loop/FR-2129/S1}
- **GIVEN** a mix runner and clock where `compile` takes 500 s and each other step 10 s
- **WHEN** a checkout is prepared on a building host
- **THEN** the event holds wall 520 s and `steps_ms` of `deps.get` 10 s, `compile` 500 s and `gatehouse.githooks` 10 s

#### Scenario: the report prints each step's median {#coding-loop/FR-2129/S2}
- **GIVEN** four events with `deps.get` at 10, 20, 30 and 40 s and `compile` at 90, 180, 270 and 360 s, and one event with `remote: true` and no steps
- **WHEN** `prepared --days 1` runs
- **THEN** the report holds `compile` 180 s and `deps.get` 20 s and `remote` 1, and the CLI prints `steps: median compile 180.0 s, deps.get 20.0 s` and `without a mix command: 1`

### Requirement: `coding-loop/FR-2130` - the loop's own VM on a seat's build takes no build lock

The `lagrange-mix` shim SHALL start every `mix lagrange.loop` it runs here on the build a seat compiled for the tree (`coding-loop/FR-1919`) as `mix do deps.loadpaths --no-deps-check --no-compile + ARGS`. That build was compiled for that tree and env, and its deps for that `mix.lock`, so no such VM SHALL run Mix's deps check, the step that takes the build lock every VM of the tree shares. This SHALL hold for every loop command, read-only or not, so `status`, `metrics` and `inbox` never wait on another VM's lock.

#### Scenario: every loop VM on a seat build loads its paths without a deps check {#coding-loop/FR-2130/S1}
- **GIVEN** a loop host whose mix is the shim and a seat that compiles the tree
- **WHEN** `mix lagrange.loop status` and then `mix lagrange.loop run --loop` run
- **THEN** each reaches the real mix as `do deps.loadpaths --no-deps-check --no-compile + lagrange.loop ...` on the seat's build, with `LAGRANGE_MIX_RUN=local-vm`
