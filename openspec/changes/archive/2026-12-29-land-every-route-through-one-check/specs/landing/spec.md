## ADDED Requirements

### Requirement: `coding-loop/FR-10391` - every writer of main runs one landing check

Every code path that moves `main` SHALL run `Gatehouse.Landing.checks/2` on the tree it lands before the move: the runner's lander, the land queue's lander before its finish gate, and `mix gatehouse.hotfix.land`. The check SHALL run the static steps of `Gatehouse.StaticCheck` under `MIX_ENV=test` with the caller's `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `MIX_EXS` unset. The train SHALL push `main` only; `green` moves by the host's check. A writer that does not call the check SHALL be a named exception with its reason in the scan test.

#### Scenario: the writers of main and green are known {#coding-loop/FR-10391/S1}
- **GIVEN** the library code and host scripts of the repository
- **WHEN** a file writes `main` or `green` on a remote or the base
- **THEN** it calls the landing check or is a named exception, and no exception is stale

### Requirement: `coding-loop/FR-10392` - a red the base has refuses no landing

A landing check finding SHALL refuse the landing only when the base tip lacks it, two findings being the same when their step, file and text without numbers match; the base's findings SHALL be read once per base commit in a kept detached checkout and cached under the common git directory. Without the base's findings, a finding in a file the change did not write SHALL be the base's. `mix lagrange.upgrade` SHALL judge its precommit red by the same rule.

#### Scenario: a red outside the diff lands {#coding-loop/FR-10392/S1}
- **GIVEN** a base whose `lib/old.ex` holds a static red and a branch that adds a green `lib/a.ex`
- **WHEN** the runner's lander or the land queue lands it, with `MIX_BUILD_ROOT` set in its own env
- **THEN** it lands, and the check ran with `MIX_BUILD_ROOT` unset and `MIX_ENV=test`

#### Scenario: the rule {#coding-loop/FR-10392/S2}
- **GIVEN** a base finding in `lib/a.ex` at line 12 and the same finding at line 14
- **WHEN** the rule judges it, with a new finding in `lib/b.ex`
- **THEN** only the `lib/b.ex` finding refuses

#### Scenario: a red inside the diff refuses {#coding-loop/FR-10392/S3}
- **GIVEN** a branch that adds a static red in `lib/a.ex`
- **WHEN** the runner's lander lands it
- **THEN** it refuses with the finding's file and line, and the base stays

### Requirement: `coding-loop/FR-10393` - the local base never moves back over an unpushed merge

With a pushing landing, `follow` SHALL move the local base only forward onto `origin`'s. A local base ahead of `origin` SHALL stay, and the next landing SHALL push its merges with its own, leased on `origin`'s value. A local base that holds merges `origin` lacks while `origin` moved on SHALL stay, and one `unpushed:SHA` item SHALL name both commits.

#### Scenario: an unpushed merge survives follow {#coding-loop/FR-10393/S1}
- **GIVEN** a local `main` one landing ahead of `origin`
- **WHEN** `follow` runs and the next change lands with `push: :main`
- **THEN** the local `main` stays, and `origin`'s `main` becomes the new merge, which holds the earlier one

### Requirement: `coding-loop/FR-10394` - a failed queue entry blocks nobody and leaves with a record

The land queue's lander SHALL skip an entry whose newest outcome at its head is `failed` and land the entries behind it; the entry SHALL be landed again only when its head changes. When the train takes a failed entry that no waiting hand-off names out of the queue, it SHALL log a `superseded` outcome with reason `returned` and open one `train:BRANCH:HEAD` item, and SHALL keep a lane that holds uncommitted files, naming it in the item.

#### Scenario: the entry behind a failed one lands {#coding-loop/FR-10394/S1}
- **GIVEN** two queued entries, the first with a static red in its diff
- **WHEN** the lander runs twice
- **THEN** the first fails at `static` naming only its own file, the second lands, and the second run lands nothing again

#### Scenario: a dequeued failed entry leaves a record {#coding-loop/FR-10394/S2}
- **GIVEN** a failed entry whose lane holds an uncommitted file, and a newer hand-off of its change
- **WHEN** the train settles the hand-offs
- **THEN** the queue is empty, a `superseded`/`returned` outcome and a `train:` item name its head, and the lane and its file stay

### Requirement: `coding-loop/FR-10395` - one lander at a time, and no landing twice

Of lander processes that find the same stale lock, exactly one SHALL take it: a taker SHALL remove a stale lock only while holding the takeover guard `lander.json.takeover` and only while the lock is still the text it judged stale. An entry whose branch ref, as its lane rebased it, is already in the base SHALL leave the queue as `superseded` with reason `merged`, so a landing re-queued by a crash between the swap and the outcome log adds no merge.

#### Scenario: one taker of a stale lock {#coding-loop/FR-10395/S1}
- **GIVEN** a lock whose process is gone
- **WHEN** twelve OS processes take it at one instant
- **THEN** exactly one holds it

#### Scenario: a crash between swap and log {#coding-loop/FR-10395/S2}
- **GIVEN** an entry that was rebased and landed, and is queued again at its pre-rebase head
- **WHEN** the lander runs
- **THEN** the entry leaves as `superseded`/`merged` and `main` is unchanged

### Requirement: `coding-loop/FR-10396` - a static red names its files in reds.jsonl

A gate's red SHALL be recorded in `.gatehouse/reds.jsonl` with the failed test's file and line, or else one row per file its output names, by the parser of `Gatehouse.Landing.findings/2`; a red that names no file SHALL keep one row without one.

#### Scenario: credo and compile reds carry their files {#coding-loop/FR-10396/S1}
- **GIVEN** a credo red in `lib/a.ex` line 12 and a compile warning in `lib/b.ex` line 12
- **WHEN** the gate records the red
- **THEN** reds.jsonl holds one row for each file with its line
