## ADDED Requirements

### Requirement: `coding-loop/FR-2228` - the loop unit runs the toolchain's mix

The unit `mix lagrange.loop setup` writes (`coding-loop/FR-141`) SHALL run the `mix` of the `bin` directory of the
Elixir that runs `setup`, never a `mix` found on `PATH`. The unit's `PATH` SHALL be the caller's with that directory
appended when missing. With no executable `mix` and `elixir` in that directory, `setup` SHALL fail naming it and SHALL
write no unit. On converge, the loop_host role SHALL remove the drop-in `30-real-mix.conf` of the loop unit when the
unit's `ExecStart` names a `mix` with an executable `elixir` beside it, and SHALL restart the running unit.

#### Scenario: a wrapper first on PATH is not the unit's mix {#coding-loop/FR-2228/S1}
- **GIVEN** a `PATH` whose first `mix` is a loop host's `lagrange-mix` and whose second is an Elixir install's
- **WHEN** `setup` writes a systemd unit
- **THEN** its `ExecStart` is the running Elixir's `bin/mix lagrange.loop watch`, and its `PATH` keeps the wrapper's directory first and holds that `bin` directory

#### Scenario: no toolchain mix, no unit {#coding-loop/FR-2228/S2}
- **GIVEN** an Elixir whose `bin` directory holds no `mix`
- **WHEN** the unit is written
- **THEN** it fails naming that directory, and no file is written

#### Scenario: the stand-in drop-in goes once the unit is right {#coding-loop/FR-2228/S3}
- **GIVEN** a running loop unit with the drop-in `30-real-mix.conf`
- **WHEN** a converge reads a unit whose `mix` has `elixir` beside it, then one whose `mix` has not
- **THEN** the first converge removes the drop-in and restarts the unit once; the second keeps the drop-in and restarts nothing

### Requirement: `coding-loop/FR-2229` - a landing with --wait waits out the host

An attached `lagrange-lane-gate REPO GATE --wait` claim of class `land` or `main` refused for the host, a refusal line
ending `the host is busy` (CPU pressure or free memory of `deployment/FR-1586`, the idle floor, the cost), SHALL wait
as a landing refused for seats waits: it SHALL print `REFUSAL; place P, this landing check waits for the host`, P the
number of landings waiting, every lane claim SHALL meanwhile be refused with `a landing check waits for the next free
seat and goes first` (`coding-loop/FR-1970`), and it SHALL take a seat once no refusal holds. While the refusal is for
the host after `LANE_GATE_LOAD_WAIT_S` seconds (default 7200) from the start of its wait, it SHALL exit 75 with
`waited S s for the host; REFUSAL` and start no unit. A claim without `--wait` or of class `lane` SHALL keep the
refusal of `deployment/FR-1586`.

#### Scenario: a train landing waits out the pressure {#coding-loop/FR-2229/S1}
- **GIVEN** a pressure file whose `some avg60` is 20.37 and a bound of 20
- **WHEN** `precommit --class land --urgent --wait` arrives, a lane `precommit` arrives while it waits, and then `some avg60` falls to 12.00
- **THEN** the landing prints `place 1, this landing check waits for the host`, the lane claim exits 75 with `a landing check waits for the next free seat and goes first`, and the landing runs and exits 0

#### Scenario: the wait is bounded {#coding-loop/FR-2229/S2}
- **GIVEN** the host of S1 with `LANE_GATE_LOAD_WAIT_S=2` and a pressure that stays
- **WHEN** the landing arrives
- **THEN** it exits 75 with `waited 2 s for the host; cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy`, starts nothing and leaves no waiting mark

#### Scenario: without --wait, or as a lane, the refusal stands {#coding-loop/FR-2229/S3}
- **GIVEN** the host of S1
- **WHEN** `precommit --class land --urgent` and `precommit --wait` arrive
- **THEN** each exits 75 at once with the pressure line

### Requirement: `coding-loop/FR-2236` - every unit the watch starts runs the watch's mix

Each transient unit the watch starts, a loop's run unit (`coding-loop/FR-262`, `coding-loop/FR-662`), an answer's
delivery unit (`coding-loop/FR-1976`) and the lander's unit (`coding-loop/FR-598`), SHALL run, as its command and as its
`ExecStopPost` reap, the `mix` of the `bin` directory of the Elixir that runs the watch, as `coding-loop/FR-2228` takes
it, never a `mix` found on `PATH`. The unit's `PATH` SHALL stay the watch's, so the commands the loop starts still reach a
loop host's `lagrange-mix` first. With no executable `mix` and `elixir` in that directory, the watch SHALL start no unit
and SHALL record the start as failed, naming the directory. The `mix deps.get` the watch runs on a moved pin or
`mix.lock` (`coding-loop/FR-319`, `coding-loop/FR-569`, `coding-loop/FR-1940`) and a run runs on a moved base
(`coding-loop/FR-1504`) SHALL run that same `mix`, so it fetches into the checkout's own `deps/`, which the restarted
watch's toolchain mix checks at boot; with no such `mix` it SHALL fail naming the directory.

#### Scenario: a wrapper first on PATH is not the mix a run unit runs {#coding-loop/FR-2236/S1}
- **GIVEN** a `PATH` whose first `mix` is a wrapper that exits 1, and a toolchain `bin` holding `mix` and `elixir`
- **WHEN** the watch starts a loop in a unit
- **THEN** the unit's command and its reap are the toolchain's `bin/mix lagrange.loop`, the loop runs, and the wrapper is never called

#### Scenario: no toolchain mix, no unit {#coding-loop/FR-2236/S2}
- **GIVEN** the `PATH` of S1 and a toolchain `bin` without `mix`
- **WHEN** the watch starts a loop
- **THEN** no `systemd-run` is called, the wrapper is never called, and the loop records one `crashed` event naming that directory

#### Scenario: a moved pin fetches with the toolchain mix {#coding-loop/FR-2236/S3}
- **GIVEN** a checkout and a toolchain `bin` holding a `mix` that records its directory and arguments, and `elixir`
- **WHEN** the watch runs `mix deps.get` for a moved pin, and again with a toolchain `bin` without `mix`
- **THEN** the toolchain's `mix` ran `deps.get` once in the checkout, and without it the fetch fails naming that directory
