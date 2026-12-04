## ADDED Requirements

### Requirement: `deployment/FR-546` - the lane gate and the prepush prepare every asset directory of the clone

`lagrange-lane-gate REPO` and `lagrange-prepush --refresh` SHALL treat as asset directories the directory of every git-tracked `package-lock.json` of the checked-out tree and the row's `assets` when set. Their clean SHALL keep each directory's `node_modules`. After `mix deps.get` they SHALL run `npm ci` in each directory whose lock hash moved since the seat's last good run or whose `node_modules` is gone, and SHALL install the browser once per seat. A row without `assets` SHALL need no setting for a product that tracks its locks.

#### Scenario: two directories survive the clean and are installed {#deployment/FR-546/S1}
- **GIVEN** a row without `assets` and a tree tracking `apps/one/assets/package-lock.json` and `apps/two/assets/package-lock.json`
- **WHEN** a lane runs `lagrange-lane-gate REPO precommit`
- **THEN** both directories are prepared after `mix deps.get`, and the gate sees both `node_modules`

#### Scenario: a second run installs nothing {#deployment/FR-546/S2}
- **GIVEN** a seat whose two `node_modules` the previous run installed
- **WHEN** the next run on the same locks starts
- **THEN** the clean keeps both and no `npm ci` runs

#### Scenario: the browser is installed once {#deployment/FR-546/S3}
- **GIVEN** two tracked locks, one naming `playwright-core`
- **WHEN** a run prepares the directories
- **THEN** the browser step runs once, in the directory that names it, and the other directory takes `--npm-only`

#### Scenario: the prepush refresh keeps every directory {#deployment/FR-546/S4}
- **GIVEN** a clone with two tracked locks and an installed `node_modules` in each
- **WHEN** `lagrange-prepush --refresh` cleans and prepares the clone
- **THEN** both `node_modules` survive the clean
