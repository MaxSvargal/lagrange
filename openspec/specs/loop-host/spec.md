# loop-host Specification

## Purpose
What a loop host provides to the coding loop: checkouts, accounts, prepush runs, the mirror hook, the staging row and the database limit.

## Requirements

### Requirement: `deployment/FR-255` - a loop checkout's own plugins are installed for its account and the probe names a missing skill

For each repository an account's row names, when the account's checkout holds
`.claude-plugin/marketplace.json`, the play SHALL, as the account, add the checkout as a
marketplace unless the account already knows it at that path, and SHALL install each plugin
the checkout's `.claude/settings.json` enables from that marketplace that is not installed.
When the marketplace was known at another path, the play SHALL point it at the checkout and
update the installed plugins, and SHALL update an installed plugin whose recorded commit differs from the checkout's `HEAD`. The task SHALL report changed only when it ran a command, and
under check mode SHALL run none. A command that fails SHALL NOT fail the play: the play SHALL
print a `warning:` naming the account, the repository and the error. `mix host.probe --loop`
SHALL print a `skill:<repository>` row per repository, `fail` when `lagrange-lane-protocol`
is neither under the checkout's `.claude/skills/` nor in an installed plugin the checkout's
settings enable, and `ok` otherwise.

#### Scenario: the checkout becomes the marketplace and its plugin is installed {#deployment/FR-255/S1}
- **GIVEN** `dev1`'s checkout holds a marketplace and settings enabling one of its plugins, and the account knows no marketplace
- **WHEN** the loop play converges, and then converges again
- **THEN** the first adds the marketplace at the checkout and installs the plugin and reports changed, and the second runs no plugin command and reports no change; a checkout with no marketplace runs none, and `--check` runs none

#### Scenario: a moved checkout re-points the marketplace {#deployment/FR-255/S2}
- **GIVEN** `dev1` knows the marketplace at another path with the plugin installed
- **WHEN** the loop play converges
- **THEN** the marketplace points at the checkout and the plugin is updated, not installed again

#### Scenario: a failed plugin command is named {#deployment/FR-255/S3}
- **GIVEN** `claude plugin marketplace add` exits 1 for `dev1`
- **WHEN** the loop play converges
- **THEN** it exits 0 with a `warning:` naming `dev1`, the repository and the error, and the setup still runs

#### Scenario: the probe fails an account whose skill does not resolve {#deployment/FR-255/S4}
- **GIVEN** one account whose enabled plugin is installed and holds the skill, and another whose enabled plugin is not installed
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints an `ok` `skill:` row for the first and a `fail` row naming the next converge for the second

### Requirement: `deployment/FR-256` - a loop account starts and awaits a prepush run with one command

For each account whose row works in a repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-prepush`, write the account's `~/.config/lagrange/prepush.env` from the row, the role's variables and the account's uid, and clone the repository's mirror to the account's prepush directory when it is missing. `lagrange-prepush BRANCH [SHA]`, run by the account, SHALL start the transient user unit `lagrange-prepush-<shortsha>` and return at once, printing the unit, the log path and the exit path. The unit SHALL fetch the branch, check out the sha detached, clean the clone except `deps` and `_build`, run `mix deps.get` and `mix prepush`, write the output to `prepush-<shortsha>.log` and the chain's status to `prepush-<shortsha>.exit`. A start while a `lagrange-prepush-*` unit of the account is active SHALL be refused naming that unit. `lagrange-prepush --wait SHORTSHA` SHALL block until the exit file exists, print the log's failing lines when the code is not 0, and exit with that code.

#### Scenario: the converge prepares the account {#deployment/FR-256/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in, and a mirror holding a branch
- **WHEN** the loop play converges, and then converges again
- **THEN** the helper is installed, `dev1`'s settings file names its clone, logs, engine socket and `lagrange-as`, the clone exists, and the second converge reports no change; an account without such a repository gets no settings file

#### Scenario: a start returns at once with the paths and the unit runs the chain {#deployment/FR-256/S2}
- **GIVEN** the converged account and a branch on the mirror
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it prints the unit `lagrange-prepush-<shortsha>`, the log and the exit path, the unit was started with the clone as its working directory and the engine socket in its environment, and the log shows the fetch, the detached checkout of the branch's sha, `mix deps.get` and `mix prepush` in that order, and the exit file holds 0

#### Scenario: a second concurrent run is refused {#deployment/FR-256/S3}
- **GIVEN** a `lagrange-prepush-*` unit of the account is active
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it exits non-zero naming the active unit and starts nothing

#### Scenario: wait returns the recorded code and names the failing lines {#deployment/FR-256/S4}
- **GIVEN** a run whose `mix prepush` fails
- **WHEN** `lagrange-prepush --wait SHORTSHA` runs
- **THEN** it exits with the recorded code and prints the log's failing lines, and for a passing run exits 0

### Requirement: `deployment/FR-259` - a loop account runs one prepush per seat

The `loop_host` play SHALL make `lagrange_loop_prepush_seats` (default 2) prepush clones per account, `~/prepush/<repo>` and `~/prepush/<repo>-N` from 2, each with the `server` remote, and write the count to `PREPUSH_SEATS`. `lagrange-prepush BRANCH [SHA]` SHALL run in the first seat without an active unit and record the seat, and with every seat busy SHALL refuse, name the running units and start nothing.

#### Scenario: the converge makes a clone per seat {#deployment/FR-259/S1}
- **WHEN** the play converges a repository marked `prepush` with two seats, twice
- **THEN** both clones exist with the `server` remote at the mirror, no third exists, and the second converge changes nothing

#### Scenario: a second run takes the second seat {#deployment/FR-259/S2}
- **WHEN** a unit is active in seat 1 and `lagrange-prepush` starts another branch
- **THEN** its unit runs in the second clone, the seat file says 2, and the first clone is untouched

### Requirement: `deployment/FR-261` - a prepush run can be cancelled

`lagrange-prepush --cancel SHORTSHA` SHALL stop an active unit and write exit code 130 to its exit file unless the unit wrote one, so `--wait` returns 130. A unit that is not active SHALL be refused.

#### Scenario: cancel stops the unit and wait returns {#deployment/FR-261/S1}
- **WHEN** a unit is active and `--cancel` names it, then `--wait` names it
- **THEN** the unit is stopped, the exit file holds 130 and `--wait` exits 130

### Requirement: `deployment/FR-263` - every seat clone of a repository shares one recorded-pass store

For the repository marked `prepush: true`, the `loop_host` play SHALL create `<lagrange_loop_mirror_root>/<repo>.passes` as a directory owned by `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775, write its path to `PREPUSH_PASSES` in each prepush account's settings, and change nothing on a second converge. Before it starts a run, `lagrange-prepush` SHALL make `.git/lagrange-test-passes`, `-skipped`, `-failed`, `-durations`, `-steady` and `-steps` of the chosen seat clone symlinks to the same-named entries under `PREPUSH_PASSES`, creating them; a real directory found there SHALL be merged into the shared one, keeping files the shared one holds, and replaced by the link. The helper and the unit it starts SHALL run with umask 002.

#### Scenario: the converge makes the shared directory {#deployment/FR-263/S1}
- **GIVEN** a prepush repository and an account with two seats
- **WHEN** the loop host converges, twice
- **THEN** `<repo>.passes` exists with mode 2775 and `PREPUSH_PASSES` names it; the second converge changes nothing

#### Scenario: two seats keep one store {#deployment/FR-263/S2}
- **GIVEN** a converged host and runs started in seats 1 and 2
- **WHEN** a pass is recorded through seat 1's `.git/lagrange-test-passes`
- **THEN** both seats' stores are symlinks to the shared directory and seat 2 sees the pass

#### Scenario: an existing store is merged {#deployment/FR-263/S3}
- **GIVEN** a seat clone with a real pass directory and a shared directory holding other passes
- **WHEN** a run starts in that seat
- **THEN** the shared directory holds both sets, the seat's store is a symlink, and a second run changes nothing

### Requirement: `deployment/FR-305` - a mirror-only repository row makes no checkout

A `lagrange_loop_repos` row MAY carry `checkout`, a boolean defaulting to
true. With `checkout: false` the `loop_host` role SHALL still create the
row's mirror and honour `git_insteadof` urls naming it, and SHALL make no
clone, no `mix lagrange.loop setup` and no loop for it. The loop rows check
SHALL refuse, naming the row, a `checkout` that is not a boolean.

#### Scenario: a mirror-only row is mirrored and not cloned {#deployment/FR-305/S1}
- **GIVEN** rows `lagrange` and `ash_sdui` with `checkout: false`
- **WHEN** the role lists the rows it checks out
- **THEN** only `lagrange` is in the list the account tasks clone and set up, while the mirror and `git_insteadof` tasks still read every row

#### Scenario: a checkout that is not a boolean is refused {#deployment/FR-305/S2}
- **GIVEN** a row whose `checkout` is the string `no`
- **WHEN** the loop rows check runs
- **THEN** it refuses naming the row

### Requirement: `deployment/FR-306` - an apt source that does not answer warns and does not stop the converge

Every apt refresh in the host roles SHALL be a task of its own that does not fail the run when a source is unreachable, and that is followed by a task that prints a warning naming the failed refresh and the module's message. The task that installs packages SHALL NOT refresh the index, and SHALL still fail when a package it names is not installable.

#### Scenario: no install task refreshes the index {#deployment/FR-306/S1}
- **GIVEN** the apt tasks of every host role
- **WHEN** a task installs or holds packages
- **THEN** it does not set `update_cache`, so a package missing after a failed refresh fails there

#### Scenario: a refresh that fails warns and the run goes on {#deployment/FR-306/S2}
- **GIVEN** a task with `update_cache: true`
- **WHEN** a source does not answer and the refresh fails
- **THEN** the task ignores the error, registers its result, and a following task prints the warning when that result failed, so the converge passes with the warning when the packages are present

### Requirement: `deployment/FR-349` - run and gate units live in a slice sized by the role

The `loop_host` role SHALL write `lagrange-runs.slice` with `MemoryHigh` and
`MemoryMax` below those of `app.slice`, and the watch SHALL start run and
gate units in it, the staging `prepush` included. A watch unit SHALL NOT be a
member of it. A second converge SHALL report no change.

#### Scenario: the slice is written {#deployment/FR-349/S1}
- **GIVEN** a loop host row
- **WHEN** the role converges twice
- **THEN** the slice file holds both limits, below those of `app.slice`, and the second converge reports no change

#### Scenario: pressure hits a run {#deployment/FR-349/S2}
- **GIVEN** a run unit started by the watch
- **WHEN** `systemctl --user show` reads its `Slice`
- **THEN** it is `lagrange-runs.slice` and the watch unit's is not

#### Scenario: the staging prepush runs in its own unit {#deployment/FR-349/S3}
- **GIVEN** a watch on a host with a user manager and a staging head with no `prepush` verdict
- **WHEN** the watch grades the head
- **THEN** the `prepush` runs in its own scope unit in `lagrange-runs.slice`, not in the watch's unit

### Requirement: `deployment/FR-317` - the prepush seat count binds every start

`lagrange-prepush` SHALL hold a lock from reading the active units to starting its own, and SHALL count every active `lagrange-prepush-*` unit, whatever seat it records and whoever started it, `lagrange-green` included. A start while that count is `PREPUSH_SEATS` or more SHALL be refused, naming the running units, and SHALL start nothing, so starts that arrive together never run more units than seats.

#### Scenario: units with no recorded seat fill the seats {#deployment/FR-317/S1}
- **GIVEN** `PREPUSH_SEATS=2` and two active prepush units that record no seat
- **WHEN** a start arrives
- **THEN** it is refused naming `all 2 seats` and `systemd-run` is not called

#### Scenario: starts that arrive together stay within the seats {#deployment/FR-317/S2}
- **GIVEN** `PREPUSH_SEATS=2` and three starts of different branches at once
- **WHEN** they all run
- **THEN** exactly two start a unit and one is refused

#### Scenario: a stale start lock is taken over {#deployment/FR-317/S3}
- **GIVEN** a start lock left by a holder that is gone: a dead pid, or no pid and older than a minute
- **WHEN** a start arrives
- **THEN** it takes the lock and starts its unit

### Requirement: `deployment/FR-318` - a newer commit supersedes the older proof of its branch

A start of a branch other than `main` SHALL cancel, as `--cancel` does, each active run of the same branch whose sha is an ancestor of the new sha, and SHALL append `superseded by <short>` to that run's log; the cancelled run's exit file SHALL hold 130. A run of `main` SHALL never be cancelled by a start.

#### Scenario: a descendant cancels its ancestor's proof {#deployment/FR-318/S1}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a descendant commit of branch `lane`
- **THEN** the older run's exit file holds 130, its log holds `superseded by <short>`, and the new unit starts

#### Scenario: a run of main is left alone {#deployment/FR-318/S2}
- **GIVEN** an active run of a commit on `main`
- **WHEN** a start arrives for a descendant commit of `main`
- **THEN** the older run is not cancelled and the new unit starts

#### Scenario: a run that is not an ancestor is left alone {#deployment/FR-318/S3}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a sibling commit of branch `lane`
- **THEN** the older run is not cancelled

### Requirement: `deployment/FR-376` - a loop host whose connections do not fit its cluster is refused

Before any command runs, a loop host's declaration SHALL be refused
when its loop cluster's connection budget exceeds the cluster's
`max_connections` less its reserve. The budget SHALL be the loop
database's limit (`deployment/FR-377`), plus the heavy runs times
what one gate needs free, plus each staging's `POOL_SIZE`, ten where
the staging sets none. The refusal SHALL name every figure and the
variable that raises the cluster's share. Each figure SHALL be the
inventory's variable, else the role's default.

#### Scenario: the dev server's rows {#deployment/FR-376/S1}
- **GIVEN** two accounts of 16 turns, two watching repositories, three heavy runs, a staging of pool 5 and `lagrange_loop_db_max_connections: 400`
- **WHEN** the declaration loads with a run pool of 2, and again with a run pool of 10
- **THEN** the first loads, and the second is refused with budget 397 over 380, naming the loop database's 344 as 32 turns x 10, 2 watches x 4 and 16 for commands, 3 heavy runs x 16, staging 5, max_connections 400 and reserve 20

#### Scenario: the role's defaults {#deployment/FR-376/S2}
- **GIVEN** rows that name no connection figure, and the dev server's rows on the default cluster of 200
- **WHEN** each declaration loads, and the dev server's again with 32 turns per account
- **THEN** both load, and the third is refused naming `lagrange_loop_db_max_connections`

#### Scenario: a staging without a pool size {#deployment/FR-376/S3}
- **GIVEN** one account of 4 turns, a staging with no `POOL_SIZE` and one with `POOL_SIZE` 3
- **WHEN** the budget is counted
- **THEN** the stagings count 13 and the loop database 24

### Requirement: `deployment/FR-377` - the loop database is held to the loop's connections

The databases role SHALL give the loop owner's database a
`CONNECTION LIMIT` of each account's turns times a run's pool, plus
each watching repository with a checkout times a watch's pool, plus
the one-off commands' share, the same figure the budget counts
(`deployment/FR-376`). It SHALL give the loop owner's role an
`idle_session_timeout`. The cluster's other databases, which the
gates use, keep the rest.

#### Scenario: the limit the budget counts {#deployment/FR-377/S1}
- **GIVEN** the dev server's rows: two accounts of 16 turns, two watching repositories, a watching row without a checkout and a row without watch
- **WHEN** the databases role converges the loop owner
- **THEN** `lagrange_loop_dev1` gets connection limit 88, the budget's figure for the same rows, the owner role gets `idle_session_timeout` `15min`, and rows that declare nothing give 48

### Requirement: `deployment/FR-379` - the loop database's limit never locks out an open session

The databases role SHALL count the sessions open on the loop owner's
database and SHALL set its `CONNECTION LIMIT` to the larger of
`deployment/FR-377`'s figure and that count plus the reserve, so a
converge never leaves a new session refused while old ones are open.
When it holds the limit above `deployment/FR-377`'s figure, it SHALL
print one line saying so and that the limit drops to that figure on a
later converge once the old sessions end. The budget SHALL count the
limit the role sets.

#### Scenario: old sessions above the computed limit {#deployment/FR-379/S1}
- **GIVEN** the dev server's rows, which compute a limit of 88, and 240 sessions open on `lagrange_loop_dev1`
- **WHEN** the databases role converges the loop owner
- **THEN** the database's connection limit is 260, the budget's figure for the same rows and sessions, and the converge prints that the limit will drop on a later converge once old sessions end

#### Scenario: few sessions leave the computed limit {#deployment/FR-379/S2}
- **GIVEN** the same rows and 10 sessions open
- **WHEN** the databases role converges the loop owner
- **THEN** the limit is 88 and no such line is printed

#### Scenario: the budget counts the held limit {#deployment/FR-379/S3}
- **GIVEN** one account of 4 turns, which computes a loop database of 24, and 240 open sessions
- **WHEN** the budget is counted with the open sessions
- **THEN** the loop database counts 260, and the whole budget adds the heavy runs' share to it; with 4 open sessions it counts 24

### Requirement: `deployment/FR-345` - a loop host serves a row's staging behind basic auth

When a loop repository row carries `serve:` with `domain`, `port`, `release`
and `migrate`, the `loop_host` role SHALL create a nologin account named after
the row outside the loop group, a database `<row>_staging` with an owner role
and an app role on the loop's Postgres cluster, the env names under `generate`
and the database passwords generated once on the host into a file only root
and the account read, a basic-auth password generated once into a file only
root reads, a Caddy site for `domain` that asks for basic auth and sets
`X-Robots-Tag: noindex` before it proxies to `127.0.0.1:port`, inbound 80 and
443 on the firewall, and a unit `<row>-serve` in a slice capped at 2G of
memory. A second converge SHALL change nothing and SHALL NOT regenerate a
secret. `LagrangeHost.LoopRows.check/1` SHALL refuse a `serve:` that misses
one of the four keys, names a reserved or slot port, reuses the loop group or
an account as the row name, or lists a `generate` entry that is not an env
name.

#### Scenario: the staging asks for a password {#deployment/FR-345/S1}

- GIVEN a loop row `shop` with `serve: [domain: "shop.example.test", port: 4950, release: "shop", migrate: "Shop.Release.migrate()"]`
- WHEN the loop host converges
- THEN a request to `shop.example.test` without credentials gets 401, the Caddy site proxies to `127.0.0.1:4950`, and the unit `shop-serve` runs as `shop`

#### Scenario: a second converge keeps the secrets {#deployment/FR-345/S2}

- GIVEN the converged host of S1
- WHEN it converges again
- THEN every task reports no change and the generated env file is byte-for-byte the same

#### Scenario: a bad serve row is refused before the play {#deployment/FR-345/S3}

- GIVEN a row whose `serve:` names port 5432
- WHEN `LoopRows.check/1` reads the rows
- THEN it fails naming the row and the reserved port

### Requirement: `deployment/FR-346` - installing a row's release swaps back on a failed probe

`lagrange-serve ROW DIR`, run by the loop owner through sudo, SHALL install the
release in DIR as a new release of ROW, run ROW's `migrate` as ROW's account
with the owner role, point `current` at it, restart `<row>-serve` and probe
`127.0.0.1:port`. When the probe gets no answer below 500 within 60 seconds it
SHALL point `current` back at the previous release, restart the unit and exit
1. It SHALL keep the three newest releases. The sudoers entry SHALL allow the
loop owner this command and no other.

#### Scenario: a good release serves {#deployment/FR-346/S1}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that answers 200
- THEN `current` names the new release and the command exits 0

#### Scenario: a broken release is swapped back {#deployment/FR-346/S2}

- GIVEN a serving row with release R1 current
- WHEN the owner runs `lagrange-serve shop DIR` with a release that never answers
- THEN `current` names R1 again, the unit runs R1 and the command exits 1

### Requirement: `deployment/FR-405` - the loop host's apt packages are the platform's, the extensions' and the host's, merged

The base role SHALL install `lagrange_base_packages + lagrange_base_extra_packages + lagrange_base_host_packages`. A roles manifest MAY name `packages:`, a list of apt packages. The loop play SHALL set `lagrange_base_extra_packages` to the manifests' lists concatenated in manifest order, each package once, and a manifest whose extension the product does not register SHALL add none. `lagrange_base_host_packages` SHALL default to `[]` in the base role, SHALL be set by no generated play, and is for an inventory's `group_vars`.

#### Scenario: the loop play merges every registered manifest's packages {#deployment/FR-405/S1}
- **GIVEN** the kernel's manifest, a registered extension naming `ghostscript` and `zip`, and a product manifest naming `qpdf` and `poppler-utils`
- **WHEN** the loop play is derived
- **THEN** its `lagrange_base_extra_packages` holds the kernel's packages, `ghostscript`, `qpdf` and `poppler-utils`, each once, in that order
- **AND** an extension the product does not register adds nothing

#### Scenario: no generated play sets the host part {#deployment/FR-405/S2}
- **WHEN** the loop play is derived
- **THEN** it does not set `lagrange_base_host_packages`
- **AND** the base role's default for it is the empty list

#### Scenario: the apt task installs the sum {#deployment/FR-405/S3}
- **GIVEN** an inventory setting `lagrange_base_host_packages` to `qpdf` and `poppler-utils`
- **WHEN** the base role's apt task is read
- **THEN** it installs the base list, the play's list and the host's list together

### Requirement: `deployment/FR-407` - the loop account's logs directory has one state a converge reaches and keeps

The `loop_host` play SHALL create the account's logs directory (`lagrange_loop_logs_dir`) from its prepush and lane-gate tasks with group `lagrange_loop_group` and mode 2775 when the account has pool users (a `lagrange_loop_claude_accounts` row with a `user`), the state the task that shares the checkout's directory with the loop group sets, and with the account's own group and mode 0755 otherwise. A second converge SHALL report no change for the logs directory. The directory above the prepush clones and the one above the lane-gate clones SHALL keep the account's group and mode 0755.

#### Scenario: an account with pool users gets the shared logs directory once {#deployment/FR-407/S1}
- **GIVEN** an account whose loop has a pool user, a prepush repository and a lane-gate repository, and a checkout under the same parent as the logs directory
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has group `lagrange_loop_group` and mode 2775 after the first converge, the second converge reports no change for it from the prepush, lane-gate and share tasks, and `~/prepush` and `~/lane-gate` stay 0755

#### Scenario: an account without pool users keeps a private logs directory {#deployment/FR-407/S2}
- **GIVEN** an account whose loop has no pool user and a prepush repository
- **WHEN** the loop play converges, and then converges again
- **THEN** the logs directory has the account's group and mode 0755, and the second converge reports no change for it

### Requirement: `deployment/FR-393` - one prepush runs per repository and branch

A start SHALL record the repository (`PREPUSH_REPO`) beside the branch of its run. A start of a branch other than `main` SHALL be refused, exit 2 and start or enqueue nothing, while a run of the same repository and branch whose sha is neither the new sha nor an ancestor of it is queued or running; the refusal SHALL name that run's unit and the `lagrange-prepush --wait SHORT` command. With `--supersede`, the start SHALL instead cancel that run as `deployment/FR-318` cancels an ancestor, exit file 130 and `superseded by <short>` in its log, and start the new one. A start of a sha whose run is queued or running, on any branch including `main`, SHALL print `attached to <short>` and that run's handle, wait on it as `--wait` does and exit with its exit code, and SHALL NOT enqueue, start a unit or remove any of that run's files.

#### Scenario: a sibling start is refused {#deployment/FR-393/S1}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit B on `lane` of `resher`, where B is not a descendant of A
- **THEN** it exits 2 naming `lagrange-prepush-<A>` and `lagrange-prepush --wait <A>`, no unit or queue entry for B exists, and A's run goes on

#### Scenario: a sibling start supersedes on request {#deployment/FR-393/S2}
- **GIVEN** the run of S1
- **WHEN** the start for B runs with `--supersede`
- **THEN** A's exit file holds 130, A's log ends with `superseded by <B>`, and a unit for B starts

#### Scenario: a same-sha start attaches {#deployment/FR-393/S3}
- **GIVEN** a running prepush of commit A whose log holds 200 lines, once on branch `lane` and once on `main`
- **WHEN** a start arrives for A on the same branch
- **THEN** it prints `attached to <A>` with A's unit, log and exit file, the log still holds its 200 lines, exactly one unit for A is active, and when A ends with exit 3 the start exits 3

#### Scenario: another repository's branch of one name is not the same branch {#deployment/FR-393/S4}
- **GIVEN** a running prepush of commit A on branch `lane` of repository `resher`
- **WHEN** a start arrives for commit C on branch `lane` of repository `lagrange`
- **THEN** it is not refused and a unit for C starts

#### Scenario: a queued sibling is refused too {#deployment/FR-393/S5}
- **GIVEN** a heavy-run queue, every seat busy and a queued run of commit A on branch `lane`
- **WHEN** a start arrives for a sibling commit B on `lane`
- **THEN** it exits 2 naming A's queue id, and the queue holds one entry for `lane`

#### Scenario: a queued sibling is superseded on request {#deployment/FR-393/S6}
- **GIVEN** the queued run of S5
- **WHEN** the start for B runs with `--supersede`
- **THEN** `mix gatehouse.heavy wait` on A's id exits 130, A's log holds `superseded by <B>`, and B is queued

#### Scenario: a same-sha start on the queue path keeps the run's files {#deployment/FR-393/S7}
- **GIVEN** a heavy-run queue and a queued run of commit A whose `.queue`, `.branch` and `.repo` files exist
- **WHEN** a start arrives for A
- **THEN** it prints `attached to <A>` with A's queue id, the queue holds one entry for A, A's files are unchanged, and the start exits as A exits

### Requirement: `deployment/FR-394` - a wait survives a lost caller

`lagrange-prepush --wait SHORT` SHALL return, each time it runs on a run that ended, the exit code of the run's exit file and the same log tail. `lagrange-prepush --attach [REPO] BRANCH` SHALL print the handle of the newest run of that repository and branch, by the time its branch file was written, and then wait on it as `--wait` does; with no such run it SHALL exit 2 naming the branch. Ending a waiting caller by a signal SHALL leave the run's unit and its files unchanged.

#### Scenario: a second wait returns the same result {#deployment/FR-394/S1}
- **GIVEN** a run of commit A that ended red with exit 3
- **WHEN** `lagrange-prepush --wait <A>` runs twice
- **THEN** both exit 3 and print the same log tail

#### Scenario: attach finds the branch's run {#deployment/FR-394/S2}
- **GIVEN** an ended run of commit A and a later running run of commit B, both on `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs and B ends green
- **THEN** it prints B's handle, not A's, and exits 0

#### Scenario: a killed caller loses nothing {#deployment/FR-394/S3}
- **GIVEN** a running prepush of commit A and a caller blocked in `lagrange-prepush --wait <A>`
- **WHEN** the caller is sent SIGTERM and a new `--wait <A>` runs after the run ends with exit 0
- **THEN** the unit ran to its end, and the new wait exits 0

#### Scenario: attach to a branch with no run {#deployment/FR-394/S4}
- **GIVEN** no run of branch `lane` of `resher`
- **WHEN** `lagrange-prepush --attach resher lane` runs
- **THEN** it exits 2 naming `lane`

### Requirement: `deployment/FR-436` - an empty mirror is seeded from the workstation's checkout a row names

A loop repository row MAY name `seed`, a checkout on the workstation (absolute, or relative to the host repository root), and `seed_ref`, a ref in it (default the row's `branch`). When that row's mirror holds no ref, the converge SHALL push `seed_ref` from the workstation to the mirror as `refs/heads/<branch>`, receiving as the mirror owner and without the workstation checkout's push hooks (the ref is copied as it is), and SHALL NOT warn that the mirror is empty. A mirror that holds a ref SHALL NOT be pushed, and a second converge SHALL change nothing.

#### Scenario: an empty seeded mirror gets its branch and a filled one is left alone {#deployment/FR-436/S1}
- **GIVEN** a row with `seed` and `seed_ref` and an empty mirror
- **WHEN** the converge runs, the seed ref moves on, and the converge runs again
- **THEN** the first run leaves the mirror's branch at the seed ref's first commit, and the second changes nothing and leaves that branch where it was

### Requirement: `deployment/FR-437` - bootstrap turns a root-only host into a converged loop host

`bootstrap.sh` SHALL accept a host repository whose `ops/host.exs` declares `kind: :loop_host` without a release or a product.env. The admin account SHALL be `ADMIN_USER`, else the product.env's `LAGRANGE_ADMIN_USER`, else the first `ansible_user` of the host's inventory; with none it SHALL stop naming the three. After the account and its sudo are proven, it SHALL run `mix host.converge` from the host repository on the workstation and SHALL NOT ship a playbook to the host.

#### Scenario: a loop host gets its inventory account and a converge from the workstation {#deployment/FR-437/S1}
- **GIVEN** a loop host repository whose inventory names `ansible_user: looper`, and no release or product.env
- **WHEN** `bootstrap.sh --root <repo> <ip>` runs
- **THEN** the account `looper` is made and proven with `sudo -n true`, `mix host.converge` runs in the repository, and nothing is copied to the host

### Requirement: `deployment/FR-438` - the loop owner gets the agent CLI at its pin

The converge SHALL install `@anthropic-ai/claude-code` at `lagrange_loop_agent_cli_version` into the loop owner's `~/.local`, as the owner, when `~/.local/bin/claude` is absent, and SHALL leave an installed one alone. Signing it in stays a person's step.

#### Scenario: an owner without the CLI gets it, and a second converge installs nothing {#deployment/FR-438/S1}
- **GIVEN** a loop owner with no `~/.local/bin/claude`
- **WHEN** the converge runs twice
- **THEN** the first run installs the pinned CLI as the owner into `~/.local`, and the second runs no install

### Requirement: `deployment/FR-440` - a product the installer sets up can run its loop setup

`mix lagrange_gen.install` SHALL add `lagrange_loop` (`only: [:dev, :test]`, `runtime: false`, a path beside the resolved `lagrange_gen` when there is one) next to `gatehouse` and `gatehouse_openspec`, so `mix lagrange.loop setup` exists in the product's checkout on a loop host. A product that already declares it SHALL keep its declaration.

#### Scenario: a product gets the loop package beside the gates {#deployment/FR-440/S1}
- **GIVEN** a bare product
- **WHEN** `mix lagrange_gen.install` runs
- **THEN** its `mix.exs` declares `lagrange_loop` with `only: [:dev, :test]` and `runtime: false`

### Requirement: `deployment/FR-1493` - the heavy slice holds the heavy runs the host admits

The `loop_host` role SHALL size `heavy.slice` from physical memory and the number of heavy runs the account admits, not from the prepush slice's ceilings, and SHALL mark the account's rootless Docker service so that systemd-oomd picks it after every unit in `heavy.slice`.

#### Scenario: two heavy runs fit under the throttle {#deployment/FR-1493/S1}
- **GIVEN** a loop host with 31 GB of memory and `lagrange_loop_heavy_runs` of 2
- **WHEN** the role renders `heavy.slice`
- **THEN** its `MemoryHigh` is at least 20G and its `MemoryMax` is above its `MemoryHigh` and below physical memory

#### Scenario: oomd spares the test databases {#deployment/FR-1493/S2}
- **GIVEN** a converged loop account
- **WHEN** the role writes the rootless Docker service's drop-in
- **THEN** the drop-in sets `ManagedOOMPreference=avoid`, and a second converge reports no change

### Requirement: `deployment/FR-1525` - the host tiers pass on the loop host

The host tiers of `packages/lagrange_host` SHALL pass on the loop host as on
the workstation: a scenario container SHALL hold every file and package its
converge, check mode and verify read, so no failure depends on whether the
host's Docker is rootless.

#### Scenario: the loop_host scenario converges on the loop host {#deployment/FR-1525/S1}
- **GIVEN** the loop host's rootless Docker and a checkout of main
- **WHEN** `molecule test -s loop_host` runs from `packages/lagrange_host/test/host_loop_molecule_test.exs`
- **THEN** every step passes, with no missing `authorized_keys` of an account

#### Scenario: the pg upgrade scenario provisions without pin errors {#deployment/FR-1525/S2}
- **GIVEN** the loop host's rootless Docker and a checkout of main
- **WHEN** `packages/lagrange_host/test/pg_upgrade_scenario_test.exs` provisions its demo host in check mode
- **THEN** `provision_pin_errors` is `0`
