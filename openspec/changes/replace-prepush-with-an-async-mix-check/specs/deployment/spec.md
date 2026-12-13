## ADDED Requirements

### Requirement: `deployment/FR-9182` - each move of main is proved by one coalescing check, and every tier each night

A push that moves `refs/heads/main` of a mirror whose row is marked prepush SHALL write the new sha to `lagrange-check-request` in the mirror, by a rename, and SHALL start no proof itself. The loop_host play SHALL install for the prepush account a `systemd --user` `lagrange-check.path`, enabled, with one `PathChanged` per prepush mirror on that request, and its oneshot `lagrange-check.service` with `Nice=19`, which runs `lagrange-green MIRROR PREPUSH REPO` for each prepush repository. `lagrange-green` SHALL hold one lock per mirror, so one proof of a mirror runs at a time, and a start that finds the lock held by a live proof SHALL exit 0. It SHALL remove the request, prove the newest `main` tip, and after each proof prove the tip again while `main` has moved to a tip no proof of its kind has judged, so a push during a proof is proved once, at its newest tip. Without `--all-tiers` it SHALL run `lagrange-prepush REPO main SHA` and record the tip in `lagrange-check`; it SHALL prove nothing when `lagrange-check` or `lagrange-green-full` already names the tip. With `--all-tiers` it SHALL run `lagrange-prepush REPO main SHA --nightly` and record the tip in `lagrange-green-full`; it SHALL prove nothing when `lagrange-green-full` names the tip. Each record SHALL be `<sha><TAB>passed` or `<sha><TAB>failed <log path>`. A pass SHALL move `green` forward to the tip and, when the tip's `.gatehouse.exs` names `deploy:`, write the tip to `lagrange-deploy-request`. A failure SHALL write `lagrange-green-failed` and leave `green`, as `deployment/FR-258` says. `lagrange-prepush` SHALL run `mix check` where the clone's `mix.exs` defines a `check` alias, else `mix prepush`. The play SHALL install `lagrange-green-full.service`, which runs `lagrange-green --all-tiers` for each prepush repository, and enable `lagrange-green-full.timer` (`Persistent=true`) on `lagrange_loop_green_full_schedule`, default `*-*-* 03:00:00`; an empty schedule SHALL remove the timer and its link and stop it. A second converge SHALL change nothing.

#### Scenario: a main move is proved with check and moves green {#deployment/FR-9182/S1}
- **GIVEN** a converged loop host and a mirror marked prepush whose `green` is the parent of the tip of `main`, and a clone whose `mix.exs` defines `check`
- **WHEN** a push moves `main` and `lagrange-check.service` runs
- **THEN** the push wrote the tip to `lagrange-check-request` and ran no `mix`; the service runs `mix check` once on the tip, writes `<tip><TAB>passed` to `lagrange-check`, moves `green` to the tip and removes the request; the path unit watches the request and a second converge changes nothing

#### Scenario: a clone without the check alias runs prepush {#deployment/FR-9182/S2}
- **GIVEN** a mirror marked prepush whose tree's `mix.exs` defines no `check`
- **WHEN** `lagrange-green` runs
- **THEN** the seat runs `mix prepush`, and with `--all-tiers` `mix prepush` and then `mix test.tiers`, and a pass writes `lagrange-green-full`

#### Scenario: the nightly unit proves every tier on the newest tip once {#deployment/FR-9182/S3}
- **GIVEN** a converged loop host with a prepush row and the default schedule
- **WHEN** `lagrange-green-full.service` runs twice, and the play converges again, then with an empty schedule
- **THEN** the default writes and links the timer on `*-*-* 03:00:00`, the service proves the tip with `--nightly` once and writes `lagrange-green-full`, a second converge changes nothing, and the empty schedule removes the timer and its link and keeps the service

#### Scenario: a failed proof marks main red and the next move is proved {#deployment/FR-9182/S4}
- **GIVEN** a mirror whose `green` is the tip's parent, and a check that fails
- **WHEN** `lagrange-green` runs, and runs again after `main` moves and the check passes
- **THEN** the first run writes `<tip><TAB>failed <log>` to `lagrange-check` and the log to `lagrange-green-failed`, leaves `green` and exits 1; the second proves the new tip, writes `passed`, moves `green` and removes the marker

#### Scenario: a push during a proof is proved once at the newest tip {#deployment/FR-9182/S5}
- **GIVEN** a mirror whose `main` moves twice while the proof of its tip runs, and a second start of `lagrange-green` while the first holds the lock
- **WHEN** both runs end
- **THEN** the second start exits 0 at once; the first proves the first tip and then only the newest tip, not the one between, and `green` names the newest tip

#### Scenario: a passing check asks for the deploy {#deployment/FR-9182/S6}
- **GIVEN** a mirror marked prepush whose tip's `.gatehouse.exs` names `deploy:`
- **WHEN** `lagrange-green` proves the tip green
- **THEN** `lagrange-deploy-request` holds the tip; a red proof writes none

### Requirement: `deployment/FR-9181` - a red check bisects its batch on the failing steps and tests and names the culprit

When a proof of `lagrange-green` (`deployment/FR-9182`) fails with an exit other than 124 and the log names failing steps (`gatehouse: red STEP:` lines) or failing test files (an ExUnit failure location `PATH_test.exs:LINE`), `lagrange-green` SHALL take as the batch the first-parent commits after `green` up to the red tip, oldest first, or the tip alone without `green`. A batch of one commit SHALL be the culprit at once. Otherwise `lagrange-green` SHALL run `lagrange-check-probe MIRROR SHA STEP... -- FILE...` (path `LAGRANGE_CHECK_PROBE`) on the batch's commits by halves, never on the red tip, and SHALL take as the culprit the first commit the probe finds red, or the tip when none is. The probe SHALL check the commit out detached in a worktree of the mirror kept per repository, and run `mix deps.get`, `mix test FILE...` and `mix gatehouse.step STEP` for each named step whose name does not begin with `test`, at `nice 19` with `MIX_ENV=test`, exiting 0 only when each passes. `lagrange-green` SHALL write `<red tip><TAB><culprit sha><TAB><changes>` to `lagrange-green-culprit` in the mirror, the changes the `Change:` trailers of the culprit's commits name (a merge's own and those of its second parent's commits after its first parent), comma-separated, or `-`. It SHALL revert nothing. A pass SHALL remove the file.

#### Scenario: a batch of one names its commit {#deployment/FR-9181/S1}
- **GIVEN** a mirror whose `green` is the parent of the red tip, the tip's commit carrying `Change: alpha`, and a red log naming the step `credo`
- **WHEN** `lagrange-green` proves the tip red
- **THEN** it runs no probe and writes `<tip><TAB><tip><TAB>alpha` to `lagrange-green-culprit`

#### Scenario: a batch is bisected on the failing steps and tests only {#deployment/FR-9181/S2}
- **GIVEN** a batch of four commits after `green`, the second carrying `Change: beta`, a red log naming the step `test` and the file `test/a_test.exs`, and a probe red on the second commit and every later one
- **WHEN** `lagrange-green` proves the tip red
- **THEN** each probe call names only `test` and `test/a_test.exs`, no probe runs on the tip, and `lagrange-green-culprit` names the second commit and `beta`; a later green proof removes the file

## REMOVED Requirements

### Requirement: `deployment/FR-295` - a landed main is proved since green, and whole each night

**Reason**: the full proof is `mix check`, run by the host on every main move and coalesced onto the newest tip, with every tier each night (owner, 2026-12-12); a proof since green and a nightly whole-proof request are a second mechanism.

**Migration**: `deployment/FR-9182` proves each main move with `mix check` and moves `green` on a pass; `lagrange-green --all-tiers` from `lagrange-green-full.timer` proves every tier each night; `lagrange-green-full-request` is no longer read.
