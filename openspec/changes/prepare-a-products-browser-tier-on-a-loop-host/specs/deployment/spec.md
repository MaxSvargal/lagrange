## ADDED Requirements

### Requirement: `deployment/FR-358` - a row's browser tier is prepared for each loop account

A `lagrange_loop_repos` row MAY carry `assets`, a relative directory of the clone holding the product's `package-lock.json`. For such a row the `loop_host` role SHALL, as each loop account, in the loop checkout at converge and in every prepush seat clone at the start of each prepush run after `mix deps.get` (the run's `git clean` keeps that directory's `node_modules`), run `npm ci` in that directory when its lock file changed since the last good run, and SHALL run `npx playwright install chromium chromium-headless-shell` from it, so the browsers are the ones the installed Playwright pins, when that version changed or a pinned browser's directory in the account's cache holds no `INSTALLATION_COMPLETE` marker. An install that leaves a pinned directory incomplete SHALL be named as a failed step and SHALL leave no stamp. Both steps SHALL run without root and SHALL leave a stamp only on success; a failed step SHALL be named with the end of its output and SHALL NOT stop the converge. When the installed browser's shared libraries do not resolve, the role SHALL name the missing libraries and install no package. A row without `assets` SHALL get neither step. The loop rows check SHALL refuse, naming the row, an `assets` that is not a relative path without `..`. A second converge SHALL report no change.

#### Scenario: a row with assets gets the install and the browser as the account {#deployment/FR-358/S1}
- **GIVEN** a row with `assets: assets` and a clone whose `assets/package-lock.json` has no stamp
- **WHEN** the loop play converges
- **THEN** `npm ci` runs in the clone's `assets` and then `npx playwright install chromium chromium-headless-shell`, both through `lagrange-as` as the account, and the stamps hold the lock file's hash and the Playwright version

#### Scenario: a second converge changes nothing {#deployment/FR-358/S2}
- **GIVEN** the converged account with unchanged lock file and Playwright version
- **WHEN** the loop play converges again
- **THEN** neither command runs and the play reports no change for them

#### Scenario: a failed step is named and leaves no stamp {#deployment/FR-358/S3}
- **GIVEN** an `npm ci` that exits non-zero
- **WHEN** the loop play converges
- **THEN** the play passes with a warning that ends with the command's output, writes no stamp, and runs the step again on the next converge

#### Scenario: a row without assets is untouched, a bad value is refused {#deployment/FR-358/S4}
- **GIVEN** a row with no `assets`, and another whose `assets` is `../x`
- **WHEN** the loop rows check and the play run
- **THEN** the first row gets neither command, and the check refuses the second naming it

#### Scenario: an unresolved library is named and nothing is installed {#deployment/FR-358/S5}
- **GIVEN** a browser binary whose `ldd` output lists a library as not found
- **WHEN** the loop play converges
- **THEN** the play names that library in a warning and runs no apt step
