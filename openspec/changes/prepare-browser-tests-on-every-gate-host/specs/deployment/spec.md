## ADDED Requirements

### Requirement: `deployment/FR-496` - the lane gate prepares a row's assets

When the repository row of a lane gate names `assets`, `lagrange-lane-gate REPO` SHALL run the browser preparer of `deployment/FR-358` in the seat clone's `assets` directory after `mix deps.get` and before the gate, and SHALL keep `<assets>/node_modules` across runs, so a run on an unchanged lock file installs nothing. A row without `assets` SHALL prepare nothing.

#### Scenario: the first run prepares the assets before the gate {#deployment/FR-496/S1}
- **GIVEN** a lane-gate row with `assets: assets` and a seat clone without `assets/node_modules`
- **WHEN** a lane runs `lagrange-lane-gate REPO precommit`
- **THEN** the preparer runs in the seat clone's `assets` after `mix deps.get`, and the gate sees the installed `node_modules`

#### Scenario: a second run on the same lock file keeps node_modules {#deployment/FR-496/S2}
- **GIVEN** a seat whose `assets/node_modules` the previous run installed
- **WHEN** the next run on the same lock file starts
- **THEN** the clean keeps `assets/node_modules` and the preparer installs nothing

#### Scenario: a row without assets prepares nothing {#deployment/FR-496/S3}
- **GIVEN** a lane-gate row without `assets`
- **WHEN** a lane runs the gate
- **THEN** only `mix deps.get` runs before it

### Requirement: `deployment/FR-498` - a host with browser tests carries the browser's libraries

When any repository row of a loop or check host names `assets`, the `loop_host` role SHALL install, as root, the system libraries Playwright's chromium loads (`lagrange_loop_browser_packages`) before it reads the browser's sandbox back. On such a host the read-back SHALL fail a browser that does not load a shared library.

#### Scenario: a row with assets installs the libraries first {#deployment/FR-498/S1}
- **GIVEN** a host whose row names `assets: assets`
- **WHEN** the operator converges it
- **THEN** the libraries of `lagrange_loop_browser_packages` are installed before the browser's sandbox read-back

#### Scenario: a missing library fails the read-back {#deployment/FR-498/S2}
- **GIVEN** a host with the browser's libraries installed, and a browser that does not load one
- **WHEN** the converge reads the browser's sandbox back
- **THEN** the converge fails and names the browser's error

### Requirement: `deployment/FR-499` - the probe starts the browser once

When a repository row of the host names `assets`, `mix host.probe --loop` SHALL start the account's installed headless shell once, headless on a blank page, and print a `browser` row: `ok` when it starts, `fail` naming each shared library it lacks with the converge as the next step, and `warn` when no browser is installed yet. A host whose rows name no `assets` SHALL print no `browser` row.

#### Scenario: an installed browser starts once {#deployment/FR-499/S1}
- **GIVEN** a host whose row names `assets`, with the headless shell installed for the loop owner
- **WHEN** the operator runs `mix host.probe --loop`
- **THEN** the `browser` row is `ok` and the shell ran once with `--headless --dump-dom about:blank`

#### Scenario: a missing library fails naming it {#deployment/FR-499/S2}
- **GIVEN** a headless shell that exits 127 with `error while loading shared libraries: libnspr4.so`
- **WHEN** the operator runs `mix host.probe --loop`
- **THEN** the `browser` row is `fail`, names `libnspr4.so`, and its next step is `mix host.converge --host NAME`
