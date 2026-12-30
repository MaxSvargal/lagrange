# spec-process Specification

## Purpose
What is checked about specs, ids, locks, changes, approvals, the archive and the roadmap.

## Requirements

### Requirement: `verification/FR-058` — a platform proposal names its consumers

Every change whose `.openspec.yaml` has `status: draft` SHALL declare a
`level:` of `platform`, `product`, `structure` or `process`. A change at
`level: platform` SHALL have a `## Consumers` section in its
`proposal.md`. The section either lists at least two consumers, or one
consumer and a `Generic:` line that is not empty, the first consumer
naming a path that exists relative to the repository root or to a
directory `openspec: [consumer_roots:]` names, and holds a `Cost:` line
and an `Escape hatch:` line; or it reads `one (incubating)` and neither
the proposal nor `tasks.md` names a `packages/<name>/lib` path. A
relative consumer root SHALL resolve against the main checkout of the
repository, so a linked worktree resolves it as the main checkout does
wherever the worktree sits. A path whose consumer root is not on disk
SHALL be reported as `not checked: <root>` and SHALL neither pass nor
fail. The check reads each change's `proposal.md` beside its
`.openspec.yaml`. `Gatehouse.OpenSpec.Consumers` SHALL find every change
that fails, and `mix gatehouse.openspec.check` SHALL run it.

#### Scenario: a draft platform proposal without consumers fails {#verification/FR-058/S1}
- **WHEN** the check reads a draft at `level: platform` whose proposal has no `## Consumers` section, a draft with no `level:`, and a draft at `level: product`
- **THEN** it fails, naming the first two and not the third

#### Scenario: consumers must be two, real and costed {#verification/FR-058/S2}
- **WHEN** the check reads three platform drafts: one naming one consumer, one whose first consumer's path does not exist, and one naming two consumers (the first an existing file) with `Cost:` and `Escape hatch:` lines
- **THEN** it fails naming the first two and not the third

#### Scenario: an incubating proposal stays out of the packages, and approved changes are not read {#verification/FR-058/S3}
- **WHEN** the check reads a platform draft whose section reads `one (incubating)`, an approved change with no `level:`, and a second incubating draft whose `tasks.md` names `packages/lagrange_engine/lib/lagrange/engine/x.ex`
- **THEN** it fails naming only the third

#### Scenario: a consumer root that is not checked out {#verification/FR-058/S4}
- **GIVEN** `consumer_roots: ["../shop"]` and no `../shop` directory
- **WHEN** the check reads a platform draft whose first consumer names `apps/shop/lib/shop.ex`, with `Cost:` and `Escape hatch:` lines
- **THEN** it does not fail, and reports `not checked: ../shop` naming the path

#### Scenario: one consumer and a Generic line pass {#verification/FR-058/S5}
- **WHEN** the check reads three platform drafts with `Cost:` and `Escape hatch:` lines: one naming one existing consumer and a `Generic:` line with text, one naming one consumer and an empty `Generic:` line, and one naming no consumer and a `Generic:` line
- **THEN** it fails naming the second and third and not the first

### Requirement: `verification/FR-070` — a requirement id ADDED twice is reported with the next free id

When two open changes ADD one requirement id, or a change ADDs an id a
spec already holds, `openspec.check` SHALL fail with a finding that names
the id, every change that claims it, and the next free id of its
namespace. The next free id SHALL be one past the highest id of that
namespace on any requirement heading in the specs, the open changes or
the archive. Several collisions in one namespace SHALL be given
consecutive ids.

#### Scenario: two changes ADD the same platform ids {#verification/FR-070/S1}
- **WHEN** `platform` holds `platform/FR-054`, `publish-packages-to-hex` ADDs `platform/FR-055` and `FR-056`, and `split-the-framework-into-its-own-repo` ADDs `platform/FR-055`, `FR-056` and `FR-057`
- **THEN** one finding names `platform/FR-055`, both changes and `next free: platform/FR-058`
- **AND** one names `platform/FR-056`, both changes and `next free: platform/FR-059`

### Requirement: `verification/FR-072` — an obligation changes only with its lock row

`openspec/specs/obligations.lock` SHALL hold one row per living requirement
id: a digest of the requirement's normative sentences (those containing
MUST, SHALL, SHOULD or REQUIRED, whitespace normalised, outside
`ash-derived` regions), and for each of its scenarios its id and a digest
of its WHEN, THEN and AND clauses. The check SHALL
fail on any requirement whose text disagrees with its row, any row naming
no requirement, and any requirement with no row, naming each id. Its
`--write` SHALL rewrite the lock from the specs. Body text outside
normative sentences SHALL NOT affect a row.

#### Scenario: a reworded obligation fails until the lock changes {#verification/FR-072/S1}
- **WHEN** one word of a MUST sentence in a requirement is changed and the lock is not
- **THEN** the check fails and names that requirement id

#### Scenario: rationale moves freely {#verification/FR-072/S2}
- **WHEN** a paragraph with no normative word is deleted from a requirement body
- **THEN** the check passes with the lock unchanged

#### Scenario: a dropped scenario fails {#verification/FR-072/S3}
- **WHEN** a scenario is removed from a requirement and the lock is not changed
- **THEN** the check fails and names that requirement id

#### Scenario: a trimmed scenario clause fails until the lock changes {#verification/FR-072/S4}
- **WHEN** a THEN clause of a scenario is shortened and the lock is not changed
- **THEN** the check fails and names that requirement id

#### Scenario: the lock is a function of the text {#verification/FR-072/S5}
- **WHEN** any requirement body has its non-normative sentences reordered, rewrapped or removed
- **THEN** `--write` produces a byte-identical lock

### Requirement: `verification/FR-073` — a living spec names only what exists

`openspec.check` SHALL fail on a backticked Elixir module name, or a
backticked repository path, in `openspec/specs/**` that resolves to no
module defined in the tree and no tracked file, naming the spec, the line
and the reference. A path with a glob SHALL resolve when the glob matches a
tracked file. A reference listed in `ops/baselines/spec_refs.baseline`
SHALL pass, and a baseline row that now resolves or appears in no spec
SHALL fail as stale.

#### Scenario: a removed module fails its spec {#verification/FR-073/S1}
- **WHEN** a spec names `Axonn.Nowhere.Thing` in backticks and no module of that name is defined
- **THEN** `openspec.check` fails and names the spec, the line and `Axonn.Nowhere.Thing`

#### Scenario: a moved file fails its spec {#verification/FR-073/S2}
- **WHEN** a spec names `apps/axonn/lib/axonn/gone.ex` in backticks and no tracked file has that path
- **THEN** `openspec.check` fails and names the reference

#### Scenario: a resolved baseline row is stale {#verification/FR-073/S3}
- **WHEN** a row in `spec_refs.baseline` names a module that is now defined
- **THEN** `openspec.check` fails and asks for the row to be removed

### Requirement: `verification/FR-074` — the derived contract lives beside the spec, not in it

`mix openspec.ash.sync` SHALL write each declarative capability's
`ash-derived` region to `openspec/specs/<cap>/contract.md`, between the
same fence markers, and SHALL leave `spec.md` holding one line that points
to that file and no `ash-derived` region. `--check` SHALL fail when either
file differs from what the DSL derives, including a `spec.md` that still
holds a region.

#### Scenario: sync writes the sidecar {#verification/FR-074/S1}
- **WHEN** `mix openspec.ash.sync` runs on a capability whose spec.md holds a derived region
- **THEN** the region is in `contract.md` between `ash-derived` fences, and `spec.md` holds the pointer line and no fence

#### Scenario: a region left in spec.md fails the check {#verification/FR-074/S2}
- **WHEN** a `spec.md` holds an `ash-derived` fence
- **THEN** `mix openspec.ash.sync --check` fails and names the file

#### Scenario: the sidecar follows the DSL {#verification/FR-074/S3}
- **WHEN** a resource gains an attribute and `contract.md` is not regenerated
- **THEN** `mix openspec.ash.sync --check` fails and names `contract.md`

### Requirement: `verification/FR-080` — a requirement or capability is printed by its id with its linked tests

The tooling SHALL print, for a requirement id, that requirement's header,
body and scenarios, each scenario followed by the test file and line of
every live test that links it, and the active changes whose deltas name
the requirement. For a scenario id it SHALL print that scenario and its
requirement's header the same way. For a capability name it SHALL print
one line per requirement with id, title and scenario count. An id or
name no living spec holds SHALL be answered with the nearest ids and a
non-zero exit.

#### Scenario: a requirement id prints the requirement and its tests {#verification/FR-080/S1}
- **GIVEN** a living requirement with two scenarios, one linked by a test and one unlinked
- **WHEN** the tool is asked for the requirement id
- **THEN** it prints the requirement, both scenarios, the linking test's file and line under the first, and "unlinked" under the second

#### Scenario: a capability prints its index {#verification/FR-080/S2}
- **WHEN** the tool is asked for a capability name
- **THEN** it prints one line per requirement with its id, title and scenario count and nothing of the bodies

#### Scenario: an unknown id names the nearest {#verification/FR-080/S3}
- **WHEN** the tool is asked for an id no living spec holds
- **THEN** it exits non-zero naming up to three ids from the same capability closest in number

### Requirement: `verification/FR-075` — the change archive has an index that is never stale

The repository SHALL keep a generated index of `openspec/changes/archive/`,
one row per archived change: its date, name, level, the capabilities its
deltas touch, the requirement ids it added, modified, removed or renamed, and
the first sentence of its proposal's Why. A tool SHALL write the index, never
a hand. The OpenSpec process check SHALL fail, naming the command that
rewrites it, when the index differs from what the tool would write.

#### Scenario: a requirement id leads to the change that decided it {#verification/FR-075/S1}
- **WHEN** a change that adds `verification/FR-900` is archived and the index is rewritten
- **THEN** the index has one row for that change listing `verification/FR-900` under added, and searching the index for the id returns that row alone

#### Scenario: an archive without its index row fails the check {#verification/FR-075/S2}
- **WHEN** a change is archived and the index is not rewritten
- **THEN** the process check fails, naming the missing change and the command that rewrites the index

### Requirement: `verification/FR-076` — an archived change carries text, and its binaries are recoverable from history

An archived change SHALL contain no binary file: an image, a video, a
compressed archive, or any file git treats as binary. The OpenSpec process
check SHALL fail, naming each such file, when one is added under
`openspec/changes/archive/`. A binary removed from an archived change SHALL
be named, with the revision that last held it, in that change's
`evidence/README.md`, so that `git show <revision>:<path>` returns its bytes.

#### Scenario: archiving a screenshot is refused {#verification/FR-076/S1}
- **WHEN** a change whose `evidence/` holds a PNG is archived
- **THEN** the process check fails, naming the PNG and saying to record it in `evidence/README.md` with the revision that holds it

#### Scenario: a removed binary is recoverable {#verification/FR-076/S2}
- **WHEN** every row of every archived `evidence/README.md` is resolved with `git show <revision>:<path>`
- **THEN** each one returns a non-empty blob

### Requirement: `verification/FR-077` — default search leaves the archive out

The repository SHALL list `openspec/changes/archive/` in a root `.ignore` file
so that ripgrep-based search leaves it out unless asked. The agent docs SHALL
say how to search the archive on purpose and how to go from a requirement id
to its change through the index.

#### Scenario: a search for a requirement id finds no archive path {#verification/FR-077/S1}
- **WHEN** `rg -l 'verification/FR-045'` runs from the repository root
- **THEN** no path under `openspec/changes/archive/` is listed, and `rg -l --no-ignore-dot 'verification/FR-045' openspec/changes/archive` lists the archived changes that name it

### Requirement: `verification/FR-078` — every gate run records each step's outcome

Every run of a gate SHALL append, for each step that ran, its time, gate,
step name, outcome (`ok`, `failed`, `unaffected`, `blocked`) and seconds to
a ledger that all worktrees of one checkout share and that is never
committed. A failure to write the ledger SHALL be printed and SHALL NOT
change the gate's result.

#### Scenario: a failing step is recorded {#verification/FR-078/S1}
- **GIVEN** two worktrees of one checkout
- **WHEN** `precommit` runs in each, and the format step fails in the second
- **THEN** the shared ledger holds both runs' rows, and the second run's format row reads `failed`

#### Scenario: an unwritable ledger does not change the gate {#verification/FR-078/S2}
- **GIVEN** a ledger path that cannot be written
- **WHEN** a gate whose steps all pass runs
- **THEN** it prints that the ledger was not written and exits 0

### Requirement: `verification/FR-994` — a design over its limit is reported

When `design_bytes:` is set, the gate SHALL report each open change's
`design.md` that is larger than the limit, naming the file and both sizes.
It SHALL end the step `warned` and SHALL NOT fail the gate on that finding.
`mix gatehouse_openspec.install` SHALL write `design_bytes: 49_152`.

#### Scenario: a large design {#verification/FR-994/S1}
- **WHEN** an open change's `design.md` is 120,000 bytes and `design_bytes:` is 60,000
- **THEN** the step ends `warned` and reports the file with both sizes

#### Scenario: an archived design is not measured {#verification/FR-994/S2}
- **WHEN** a design over the limit sits under `openspec/changes/archive/`
- **THEN** the step reports nothing for it

#### Scenario: an install sets the default limit {#verification/FR-994/S3}
- **WHEN** `mix gatehouse_openspec.install` runs in a project with no `design_bytes:`
- **THEN** `.gatehouse.exs` holds `design_bytes: 49_152`

### Requirement: `verification/FR-1012` — a broken dependency graph is a finding

The status check SHALL report a cycle in `depends_on`, naming its
changes in order; a dependency that names no change on the tree or in
the archive index; and, when `openspec: [streams:]` lists the product's
streams, a `stream:` not in the list.

#### Scenario: a cycle {#verification/FR-1012/S1}
- **GIVEN** B depends on C and C depends on B
- **WHEN** the status check runs
- **THEN** it fails naming B and C, and the roadmap puts neither in a wave

#### Scenario: a dangling dependency {#verification/FR-1012/S2}
- **WHEN** a change depends on `155` and no change `155` exists on the tree or in the archive
- **THEN** the status check fails naming the change and `155`

#### Scenario: an archived dependency {#verification/FR-1012/S3}
- **GIVEN** a change that depends on `B`, and `B` archived under a date-prefixed folder and listed in the archive index
- **WHEN** the status check runs
- **THEN** it reports nothing for that dependency

### Requirement: `verification/FR-1105` - id_next reserves the ids it prints for the asking branch

`mix gatehouse.openspec.id_next` SHALL record each id it prints, with
the current branch, the worktree and the time, in a file under the
checkout's common git directory that every worktree shares and nothing
commits, and SHALL NOT print an id reserved there, by its own branch
or another. It SHALL read and write the file under an exclusive lock,
so concurrent calls print distinct ids. A reservation SHALL end when
its id is declared on the base branch or its branch no longer exists.
With `--peek` it SHALL print the next ids and record nothing.

#### Scenario: two worktrees in turn {#verification/FR-1105/S1}
- **GIVEN** a fixture repository with a `verification` spec whose highest id is `verification/FR-010`, and two linked worktrees on branches `a` and `b`
- **WHEN** `id_next verification` runs in `a`, then in `b`, then in `a` again
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and `a` then gets `verification/FR-013`

#### Scenario: a reservation ends {#verification/FR-1105/S2}
- **GIVEN** the fixture of S1 after `a` and `b` asked once each
- **WHEN** the worktree of `b` is removed and branch `b` deleted, then `id_next verification` runs in a third worktree on branch `c`
- **THEN** `c` gets `verification/FR-012`, and the reservation file no longer lists `b`

#### Scenario: concurrent calls {#verification/FR-1105/S3}
- **GIVEN** the fixture of S1 with eight worktrees on eight branches
- **WHEN** `id_next verification` runs in all eight at once
- **THEN** the eight printed ids are distinct

#### Scenario: a peek reserves nothing {#verification/FR-1105/S4}
- **GIVEN** the fixture of S1 before any call
- **WHEN** `id_next verification --peek` runs in `a`, then `id_next verification` runs in `b`
- **THEN** both print `verification/FR-011`, and the reservation file lists it for `b` only

### Requirement: `verification/FR-1069` - the derived contract is generated in any product

`mix gatehouse.openspec.ash_sync` SHALL derive the sidecars of
`verification/FR-074` from the Ash domains that the project's own OTP apps
list under `ash_domains`. A domain's capability SHALL be the one
`openspec: [ash_sync: [capabilities:]]` maps it to, else the last segment
of its module name in kebab case. The count of actions with no
description SHALL be held against the file `ash_sync: [ceiling:]` names,
and with no such setting SHALL be printed and SHALL NOT fail. The task's
code SHALL name no product.

#### Scenario: a domain's capability comes from its name or the setting {#verification/FR-1069/S1}
- **GIVEN** a fixture project with the domain `Shop.SalesOrders`
- **WHEN** the sync runs with no mapping, then with `capabilities: %{Shop.SalesOrders => "sales"}`
- **THEN** it writes `openspec/specs/sales-orders/contract.md` the first time and `openspec/specs/sales/contract.md` the second

#### Scenario: no ceiling setting {#verification/FR-1069/S2}
- **GIVEN** a fixture domain with one action that has no description, and no `ceiling:` setting
- **WHEN** `--check` runs on sidecars that match the DSL
- **THEN** it passes and prints a count of one

#### Scenario: the platform checks its own sidecars {#verification/FR-1069/S3}
- **WHEN** `mix gatehouse.openspec.ash_sync --check` runs in the Lagrange workspace on a clean checkout
- **THEN** it passes

### Requirement: `verification/FR-1070` - a change folder holds only the files the process reads

`Gatehouse.OpenSpec.ChangeFiles` SHALL fail on each file under an open
change that is not named `.openspec.yaml`, `contract.yaml` or
`.baseline.json`, does not have an allowed extension, and is not under an
allowed directory, naming the file. The allowed extensions SHALL default
to `.md`, `.tsv`, `.txt`, `.png`, `.jpg`, `.svg` and `.html`, and the
allowed directories to `contract`, `proposed`, `scr`, `evidence`, `spike`
and `measurements`; `openspec: [change_files:]` SHALL add to either list.
Archived changes SHALL NOT be read.

#### Scenario: a stray source file {#verification/FR-1070/S1}
- **WHEN** an open change holds `notes.ex` beside its `proposal.md`
- **THEN** the check fails naming `notes.ex`

#### Scenario: files the process reads {#verification/FR-1070/S2}
- **WHEN** an open change holds `contract/orders_test.exs`, `evidence/run.log`, `proposed/contract.yaml` and `specs/sales/spec.md`
- **THEN** the check passes

#### Scenario: a product adds an extension {#verification/FR-1070/S3}
- **GIVEN** `change_files: [extensions: [".csv"]]`
- **WHEN** an open change holds `rates.csv`
- **THEN** the check passes

### Requirement: `verification/FR-1071` - a dated incident leaves the living spec for a pointer

`mix gatehouse.openspec.evidence` SHALL find each paragraph of a living
spec's requirement that carries no normative keyword and either a dated
marker (`MEASURED`, `REPORTED` or `OBSERVED` with an ISO date) or the
name of an archived change, and whose text an archived delta holds. It
SHALL replace that paragraph with one `Evidence:` line linking that
delta. A paragraph that no archived delta holds SHALL be left and
reported. `--check` SHALL fail naming each paragraph it would move, and
each `Evidence:` line whose link does not resolve, and SHALL change no
file.

#### Scenario: an incident paragraph becomes a pointer {#verification/FR-1071/S1}
- **GIVEN** a requirement paragraph reading `MEASURED 2026-09-07: p95 was 840 ms` that the archived change `2026-09-07-cache-reads` holds
- **WHEN** the task runs
- **THEN** the paragraph is replaced by an `Evidence:` line linking that change's delta, and the requirement's normative text is unchanged

#### Scenario: a paragraph no archive holds {#verification/FR-1071/S2}
- **WHEN** a dated paragraph matches no archived delta
- **THEN** the task leaves it and names it

#### Scenario: check mode reads only {#verification/FR-1071/S3}
- **WHEN** `--check` runs over a spec holding one movable paragraph and one `Evidence: .` line
- **THEN** it fails naming both and no file changes

### Requirement: `verification/FR-1072` - every living requirement and scenario has an anchor

`mix gatehouse.openspec.hygiene` SHALL give each requirement heading of a
living spec that has no id the next free id of its capability from
`Gatehouse.OpenSpec.IdNext`, and each scenario heading with no anchor the
next `{#<id>/S<n>}` of its requirement. `--check` SHALL fail naming each
heading it would change, and SHALL change no file. It SHALL report,
without failing, a requirement with more than five normative sentences as
`Gatehouse.OpenSpec.ObligationLock` counts them.

#### Scenario: an unanchored scenario takes the next number {#verification/FR-1072/S1}
- **GIVEN** a requirement whose scenarios are anchored `S1` and `S2` and a third is not
- **WHEN** the task runs
- **THEN** the third heading ends `{#<id>/S3}` and no other line changes

#### Scenario: check mode reads only {#verification/FR-1072/S2}
- **WHEN** `--check` runs over a spec with one requirement heading with no id
- **THEN** it fails naming the heading and the file is unchanged

#### Scenario: a long requirement is reported {#verification/FR-1072/S3}
- **WHEN** a requirement holds six sentences with `SHALL`
- **THEN** the task names it and passes

### Requirement: `verification/FR-1074` - a tick's notes have a shape, or the task says it has no behaviour

When `tick_requires:` names lines, `Gatehouse.OpenSpec.TaskLedger` SHALL
also refuse a required note that does not read
`<path>[:<line>] -- <what>` with a path that exists in the working tree,
naming the task and the note. A task line holding
`{no-behavior: <reason>}` with a non-empty reason SHALL need none of the
required notes. A marker with an empty reason, or one that does not close
on its line, SHALL be refused.

#### Scenario: a note with no path {#verification/FR-1074/S1}
- **WHEN** the diff ticks a task whose `Fault-injection:` note reads `dropped the guard`
- **THEN** the ledger names the task and the note

#### Scenario: an opt-out with a reason {#verification/FR-1074/S2}
- **WHEN** the diff ticks `- [x] 2.1 Reword the guide {no-behavior: docs only}` with no notes
- **THEN** the ledger finds nothing for it

#### Scenario: an opt-out with no reason {#verification/FR-1074/S3}
- **WHEN** the diff ticks a task holding `{no-behavior: }`
- **THEN** the ledger names the task

### Requirement: `verification/FR-1075` - the examples lints run in any product

`lagrange_engine` SHALL ship `lagrange.engine.lint.examples`,
`lagrange.engine.lint.tautology` and `lagrange.engine.lint.max_runs`, and
`lagrange_test_kit` SHALL ship `lagrange_test_kit.untested_actions`. Each
SHALL read the apps of the Mix project it runs in, their `ash_domains`,
and each app's `lib/` and `test/`, and SHALL take a ceiling only from a
`--ceiling <path>` flag. With no ceiling a task SHALL print its count and
pass. No task's code SHALL name a product.

#### Scenario: a project with no axonn paths {#verification/FR-1075/S1}
- **GIVEN** a fixture umbrella with the app `shop`, one domain with a write action no test calls, and no ceiling flag
- **WHEN** `lagrange_test_kit.untested_actions` runs
- **THEN** it prints a count of one naming the domain, the function and the action, and passes

#### Scenario: a ceiling flag holds the count {#verification/FR-1075/S2}
- **GIVEN** the same fixture and a ceiling file holding `0`
- **WHEN** the task runs with `--ceiling` naming that file
- **THEN** it fails naming the count and the file

#### Scenario: the tautology lint finds the product's companions {#verification/FR-1075/S3}
- **GIVEN** a fixture app with an `ensures` check that calls the action it checks, in a companion under `apps/shop/test/`
- **WHEN** `lagrange.engine.lint.tautology` runs with no flags
- **THEN** it fails naming that check

### Requirement: `verification/FR-1158` - id_next claims each id on the shared remote

`mix gatehouse.openspec.id_next` SHALL claim each id it prints by
creating `refs/ids/<capability>/<FR-n>` on the configured remote with a
push that does not force, SHALL NOT print an id whose ref already exists
there, whoever made it, and SHALL keep `gatehouse/ids.tsv` as the local
cache. With `--claim ID...` it SHALL claim the ids given and fail on a
taken one, naming the holder and the next free id. It SHALL delete the
ref of an id the base branch declares. When the remote is not
configured or does not answer, it SHALL print the ids from the local
file, warn on stderr, and exit 0.

#### Scenario: two clones in turn {#verification/FR-1158/S1}
- **GIVEN** a bare remote and two clones of it, `a` and `b`, whose highest `verification` id is `verification/FR-010`
- **WHEN** `id_next verification` runs in `a`, then in `b`
- **THEN** `a` gets `verification/FR-011`, `b` gets `verification/FR-012`, and the remote holds `refs/ids/verification/FR-011` and `FR-012`

#### Scenario: a lost race takes the next number {#verification/FR-1158/S2}
- **GIVEN** the fixture of S1, and the ref for `verification/FR-011` created on the remote by `b` after `a` listed the remote
- **WHEN** `a` claims `verification/FR-011`
- **THEN** the push is rejected, `a` claims `verification/FR-012` instead, and prints only that

#### Scenario: an unreachable remote does not block {#verification/FR-1158/S3}
- **GIVEN** the fixture of S1 with the remote path removed
- **WHEN** `id_next verification` runs in `a`
- **THEN** it prints `verification/FR-011`, warns that claims are not shared, exits 0, and `ids.tsv` lists the id

#### Scenario: a declared id frees its ref {#verification/FR-1158/S4}
- **GIVEN** the fixture of S1 after `a` claimed `verification/FR-011` and the base branch then declared it
- **WHEN** `id_next verification` runs in `b`
- **THEN** `b` gets `verification/FR-012` and the remote no longer holds `refs/ids/verification/FR-011`

#### Scenario: a hand-picked id {#verification/FR-1158/S5}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next --claim verification/FR-011`, then `id_next --claim verification/FR-020`
- **THEN** the first fails naming `b` and `verification/FR-012`, and the second succeeds and creates `refs/ids/verification/FR-020`

#### Scenario: a loop checkout has a server remote {#verification/FR-1158/S6}
- **GIVEN** a loop account whose checkout, or whose prepush clone, has only `origin` or a `server` remote at another URL
- **WHEN** the `loop_host` role converges twice
- **THEN** the first run adds or re-points `server` to the repository's mirror path and the second changes nothing

#### Scenario: a peek lists remote claims {#verification/FR-1158/S7}
- **GIVEN** the fixture of S1 after `b` claimed `verification/FR-011`
- **WHEN** `a` runs `id_next verification --peek`
- **THEN** it shows `verification/FR-012` and creates no ref and no row

### Requirement: `verification/FR-1159` - the lane protocol tells every role to run id_next

`lagrange-lane-protocol`, the skill every role prompt names, SHALL have
a section that tells the agent to run `mix gatehouse.openspec.id_next
CAPABILITY` before it writes a new requirement id, never to pick one by
hand, and to run `mix gatehouse.openspec.id_next --claim ID` for an id
it already wrote. The installed copies for Claude and Cursor SHALL
carry the same text.

#### Scenario: the protocol names the command {#verification/FR-1159/S1}
- **GIVEN** the shipped `lagrange-lane-protocol` skill
- **WHEN** its text is read
- **THEN** it holds a requirement-ids section naming `mix gatehouse.openspec.id_next` and `--claim`

#### Scenario: installed copies agree {#verification/FR-1159/S2}
- **GIVEN** the skills installed for Claude and for Cursor into a scratch project
- **WHEN** each `lagrange-lane-protocol` is read
- **THEN** both hold the section of S1

#### Scenario: the loop prompt reaches the protocol {#verification/FR-1159/S3}
- **GIVEN** a coder, a planner and a reviewer `RolePrompt`
- **WHEN** each renders
- **THEN** each holds the line `Follow lagrange-lane-protocol.`

### Requirement: `verification/FR-1160` - precommit flags a new id nobody reserved

`precommit` SHALL run a step that finds each requirement id the branch
adds against the base ref and reports a finding for each id that has no
reservation row for this branch in `ids.tsv` and no ref on the remote,
and for each id whose ref another branch holds. Each finding SHALL name
the fix command, `mix gatehouse.openspec.id_next --claim <id>` or the
next free id. An id the base already declares SHALL NOT be reported. A
finding SHALL block only an agent whose remote answers; for any other
actor, a clone with no remote, or an unreachable remote it SHALL be
advisory.

#### Scenario: a hand-picked id {#verification/FR-1160/S1}
- **GIVEN** a branch whose change adds `verification/FR-011` and no reservation exists
- **WHEN** the step runs
- **THEN** it reports one finding that names `mix gatehouse.openspec.id_next --claim verification/FR-011`

#### Scenario: a reserved id {#verification/FR-1160/S2}
- **GIVEN** the branch of S1 after `id_next verification` printed `verification/FR-011` for it
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: another branch holds the id {#verification/FR-1160/S3}
- **GIVEN** the remote holds `refs/ids/verification/FR-011` made by another branch, and this branch adds the same id
- **WHEN** the step runs
- **THEN** the finding names the other branch and the next free id

#### Scenario: an id already on the base {#verification/FR-1160/S4}
- **GIVEN** a branch whose change MODIFIES `verification/FR-011`, which the base declares
- **WHEN** the step runs
- **THEN** it reports nothing

#### Scenario: no remote answers {#verification/FR-1160/S5}
- **GIVEN** the branch of S1 and an unreachable remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0

#### Scenario: a person, or a clone with no remote {#verification/FR-1160/S6}
- **GIVEN** the branch of S1, run by a person, or by an agent in a clone with no remote
- **WHEN** the step runs
- **THEN** the finding is advisory and the step exits 0

### Requirement: `verification/FR-1177` — the approval check trusts no commit marker

The agent-approval part of the status check (`verification/FR-1009`)
SHALL read a change's status where HEAD left the base and SHALL NOT
exempt a status set in a commit because of that commit's message,
trailers or author: an agent session can write any of them, so an
`Approved-By:` trailer on a lane branch is no proof that a person or the
orchestrator approved. A change approved on the lane reaches an agent's
diff check as approved only once its approval commit is in the base.

#### Scenario: an approval commit with the approve command's trailers {#verification/FR-1177/S1}
- **GIVEN** a lane commit that sets a draft change to `approved` with the message trailers `mix gatehouse.openspec.approve` writes (`Approved-By: orchestrator`, `Approval-Rule:`, `Person:`)
- **WHEN** the status check runs for an agent against `main`
- **THEN** it names the change as an agent's diff setting `status: approved`

### Requirement: `verification/FR-1187` - an approval needs a contract to move

`mix gatehouse.openspec.approve CHANGE` SHALL refuse a change that has at
least one task in its `tasks.md` and holds neither `proposed/contract.yaml`
nor an approved `contract.yaml`, unless the change sets `skip_specs: true`.
The refusal SHALL name the change and the missing file, SHALL give the
fix (write `proposed/contract.yaml` with status `draft`, level, version,
`requires`, `resources` and a scenario list), SHALL leave the change a
draft and SHALL approve the other named changes. The `openspec-propose`
skill SHALL always write `proposed/contract.yaml` for a change that has
tasks.

#### Scenario: a change with tasks and no contract {#verification/FR-1187/S1}
- **GIVEN** a valid draft with tasks, no `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** a person or the orchestrator runs `mix gatehouse.openspec.approve` on it
- **THEN** it refuses, names the missing `proposed/contract.yaml`, states how to write it and leaves the status a draft

#### Scenario: a contract waits or exists {#verification/FR-1187/S2}
- **GIVEN** one draft with a `proposed/contract.yaml` and one `skip_specs: true` draft with none
- **WHEN** both are approved
- **THEN** both are approved

#### Scenario: the propose skill writes the contract {#verification/FR-1187/S3}
- **GIVEN** the `openspec-propose` skill text shipped in the plugin
- **WHEN** a lint reads it
- **THEN** it tells the agent to write `proposed/contract.yaml` for every change with tasks

### Requirement: `verification/FR-1188` - a change that modifies a guard needs a person

The guards SHALL be listed once, in `openspec/guards.txt`, one requirement
id per line: the verification requirements of the `:readonly`,
`test_integrity` and task-ledger steps (`verification/FR-1003`,
`verification/FR-1002`, `verification/FR-1004`), of the push guard
(`testing/FR-1112`) and of the hooks (`verification/FR-1050`,
`verification/FR-1052`). `mix gatehouse.openspec.approve` SHALL print, for
each change it reads, every requirement its spec delta modifies or removes
that the list holds, and SHALL record them in the change's `.openspec.yaml`
as `guards:`. It SHALL refuse such a change for the orchestrator actor
(`--by orchestrator`), naming the requirements and `--by person`, and
approve it for the person actor. A change whose delta only adds a
requirement or touches none in the list is approved as before.

#### Scenario: an orchestrator approval is refused {#verification/FR-1188/S1}
- **GIVEN** a valid draft whose delta modifies `verification/FR-1002`
- **WHEN** `mix gatehouse.openspec.approve --by orchestrator` runs on it
- **THEN** it prints `verification/FR-1002`, refuses the change naming `--by person`, and leaves it a draft

#### Scenario: a person approves and the change records the guard {#verification/FR-1188/S2}
- **GIVEN** the same draft, and one that removes `verification/FR-1003`
- **WHEN** a person approves both
- **THEN** both are approved, each printing its guards, and each `.openspec.yaml` holds `guards:` with those ids

#### Scenario: a change outside the list {#verification/FR-1188/S3}
- **GIVEN** a draft that modifies a requirement not in `openspec/guards.txt` and one that only adds a requirement
- **WHEN** the orchestrator approves both
- **THEN** both are approved and neither prints a guard

### Requirement: `spec-process/FR-006` - the no-behavior marker in Russian

Every reader of a task's no-behavior marker (the task commit, the task
ledger, the lane report, the tier rules and the debt origins) SHALL accept
`{no-behavior: REASON}`, `{no behavior: REASON}` and `{\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f: REASON}`
alike. Unicode escapes in this document denote the actual Cyrillic characters.
A marker inside backticks is quoted, not set.

#### Scenario: a tick marked in Russian {#spec-process/FR-006/S1}
- **GIVEN** a staged `tasks.md` that ticks a task whose note line is `{\u043d\u0435\u0442 \u043f\u043e\u0432\u0435\u0434\u0435\u043d\u0438\u044f: \u0442\u043e\u043b\u044c\u043a\u043e \u0434\u043e\u043a\u0443\u043c\u0435\u043d\u0442\u0430\u0446\u0438\u044f}` and that has no `Fault-injection:` or `Caught-by:` line
- **WHEN** `mix gatehouse.openspec.task_commit CHANGE --ticked` runs
- **THEN** the commit is made, as it is for `{no-behavior: docs only}`

### Requirement: `verification/FR-9146` - a thin task is a readiness warning

`Gatehouse.OpenSpec.Ready` SHALL warn, naming the change and the task, for each open task that carries no `{no-behavior:}` marker, is not tiered `gate` or `mechanical`, and whose text, its indented lines included, names no file path or no scenario id by the patterns of `verification/FR-9145`. The warning SHALL say which of the two is missing and SHALL be reported where the `{tokens: N}` warning is. It SHALL NOT refuse approval, a check or a pick.

#### Scenario: a task without a scenario id is warned {#verification/FR-9146/S1}
- **GIVEN** a change whose task 1.1 names `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and no scenario id, task 1.2 names a file and `coding-loop/FR-2157/S1` on an indented line, and task 1.3 is `{tier: mechanical}` with neither
- **WHEN** readiness runs
- **THEN** it warns for 1.1 naming the missing scenario id, and nothing for 1.2 or 1.3

#### Scenario: a no-behaviour task is not warned {#verification/FR-9146/S2}
- **GIVEN** a task carrying `{no-behavior: docs only}` that names no file and no scenario
- **WHEN** readiness runs
- **THEN** it reports no thin-task warning for that task

### Requirement: `verification/FR-9144` - a task's tier is a marker the settings name

`openspec: [tiers:]` SHALL list the tier names a task may carry, default `[:gate, :mechanical, :standard, :deep]`, and a product's `.gatehouse.exs` SHALL be able to replace the list. `mix openspec.check` SHALL report each open task line whose `{tier: NAME}` names a tier the list does not hold, naming the change, the task and the allowed names. `Gatehouse.OpenSpec.Ready` SHALL report an open task with no `{tier:}` marker as a warning of a new kind `:tier`, comparing tier names as strings; a missing tier SHALL never refuse a check, an approval or a launch. A `{key: value}` inside backticks SHALL NOT count as a marker, and readiness SHALL warn for a task that carries two markers of one key.

#### Scenario: an unknown tier is reported {#verification/FR-9144/S1}
- **GIVEN** a change whose task 1.1 carries `{tier: cheap}` and task 1.2 `{tier: mechanical}`, under the default settings
- **WHEN** the tree check runs
- **THEN** it names task 1.1, `cheap` and the four default names, and nothing for 1.2

#### Scenario: a product's own list {#verification/FR-9144/S2}
- **GIVEN** `openspec: [tiers: [:mechanical, :standard]]` and a task carrying `{tier: deep}`, and another task with no tier
- **WHEN** the tree check and the readiness check run
- **THEN** the tree check names the `deep` task, and readiness gives one `:tier` warning for the task with no tier

#### Scenario: a marker in backticks is text {#verification/FR-9144/S3}
- **GIVEN** a task line `{tier: mechanical} Tell the planner to write a `{tier:}` on each task`
- **WHEN** its markers are read
- **THEN** its tier is `mechanical` and readiness reports no duplicate marker

### Requirement: `verification/FR-9145` - tiers are assigned by rule at approval and by command

`Gatehouse.OpenSpec.Tier.assign/2` SHALL give each open task of a change that carries no `{tier:}` marker the first tier of these rules whose name the settings list: `gate` for a task whose `{no-behavior:}` reason starts with `gate`; `deep` for a task of a change whose `blast_radius` is `critical`, or whose text, its indented lines included, names a path listed in `openspec/guards.txt`, a scenario id of a capability listed in `openspec: [deep_capabilities:]` (default `[]`), or a field listed in `openspec: [tenant_fields:]` (default `["tenant_id"]`); `mechanical` for any other `{no-behavior:}` task, or a task that names at least one path and whose named paths are all under `docs/`, `priv/repo/seeds`, `config/` or end in `.md`; `standard` for a task whose text, its indented lines included, names a file path and a scenario id; else `deep`. A task that carries a tier SHALL keep it, except that a carried `mechanical` or `standard` tier SHALL be raised to `deep` when the `deep` rule matches, and the assignment SHALL name the rule that raised it. `mix gatehouse.openspec.approve` SHALL write the assigned markers at the end of each task line in the approval's commit. `mix gatehouse.openspec.tier [CHANGE...]` SHALL print each assignment it would make over the named changes, or every open change, and with `--write` write them.

#### Scenario: the rules {#verification/FR-9145/S1}
- **GIVEN** a `coupled` change with task 1.1 naming only `docs/agents/testing.md`, task 2.1 naming `lib/foo.ex` and `cap/FR-1/S1`, task 2.2 naming `lib/bar.ex` and no scenario, task 2.3 carrying `{tier: mechanical}` and naming `lib/baz.ex`, task 2.4 naming no path and no scenario, task 2.5 naming `lib/qux.ex` and `cap/FR-2/S1` with an indented line naming `tenant_id`, task 2.6 carrying `{tier: standard}` and naming `lib/acl.ex` and `access/FR-3/S1` under `openspec: [deep_capabilities: ["access"]]`, and task 3.1 `{no-behavior: gate runs; no logic}`
- **WHEN** tiers are assigned
- **THEN** 1.1 is `mechanical`, 2.1 `standard`, 2.2 `deep`, 2.3 stays `mechanical`, 2.4 is `deep`, 2.5 is `deep`, 2.6 is raised to `deep` naming `deep_capabilities`, and 3.1 is `gate`

#### Scenario: approval writes them {#verification/FR-9145/S2}
- **GIVEN** a draft change whose two tasks carry no tier
- **WHEN** it is approved with `commit: true`
- **THEN** the approval commit holds `tasks.md` with a `{tier:}` marker on both lines, and the change is `approved`

#### Scenario: the command over approved changes {#verification/FR-9145/S3}
- **GIVEN** two approved changes with untiered open tasks and one ticked task
- **WHEN** `mix gatehouse.openspec.tier` runs, then with `--write`
- **THEN** the first run prints each assignment and writes nothing; the second writes the markers on the open tasks only

### Requirement: `verification/FR-1398` - every task record is checked across the archive on demand

`mix gatehouse.openspec.records` SHALL read every `tasks.md` under
`openspec/changes/`, archived changes included, and for each note of a
ticked task that starts with a line of `openspec: [tick_requires:]` SHALL
check that the note's path exists in the working tree. A missing path under
`openspec/changes/<id>/` SHALL be looked up under
`openspec/changes/archive/*-<id>/`. A path listed in the file named by
`openspec: [removed_files:]` SHALL pass. Each dead record SHALL print one
line naming the `tasks.md`, its line, the label and the path, and the task
SHALL exit 1 when any record is dead and 0 otherwise. No commit gate SHALL
run it.

#### Scenario: a deleted test is reported {#verification/FR-1398/S1}
- **GIVEN** an archived change whose ticked task notes `Caught-by: test/a_test.exs:3 -- "x"`, and no `test/a_test.exs`
- **WHEN** `mix gatehouse.openspec.records` runs
- **THEN** it prints the archived `tasks.md`, the note's line, `Caught-by` and `test/a_test.exs`, and exits 1

#### Scenario: an archived change path and a removed file pass {#verification/FR-1398/S2}
- **GIVEN** one note naming `openspec/changes/c/contract/x_test.exs` with the file under `archive/2026-11-01-c/`, and one naming a deleted file listed in the `removed_files:` file
- **WHEN** the task runs
- **THEN** it prints nothing and exits 0

### Requirement: `verification/FR-1380` - a new draft declares the metric it moves

A change's `.openspec.yaml` SHALL declare the metric it moves as `metric: NAME DIRECTION`, NAME matching `[a-z][a-z0-9_]*` and DIRECTION being `lower` or `higher`. With `openspec: [metric_from: DATE]`, `mix gatehouse.openspec.check` SHALL fail, naming the change, on each draft whose `created:` is on or after DATE and whose `metric:` is missing or malformed, and `mix gatehouse.openspec.approve` SHALL refuse such a draft with the rule `approve.no_metric` and approve nothing. A draft created before DATE, a change that is not a draft, and a tree with no `metric_from` SHALL be judged by neither. A split follow-up (`coding-loop/FR-651`) SHALL carry its parent's line.

#### Scenario: a new draft without a metric fails the check {#verification/FR-1380/S1}
- **GIVEN** `metric_from: "2026-11-21"` and a draft created 2026-11-21 with no `metric:` line
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding naming the draft and `metric:`

#### Scenario: a malformed metric fails the check {#verification/FR-1380/S2}
- **GIVEN** `metric_from: "2026-11-21"` and drafts created 2026-11-22 with `metric: Turn Time lower` and `metric: turn_time faster`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding for each, and a draft with `metric: turn_time lower` has none

#### Scenario: an older draft and an approved change are not judged {#verification/FR-1380/S3}
- **GIVEN** `metric_from: "2026-11-21"`, a draft created 2026-11-20 and an approved change created 2026-11-22, both without `metric:`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports no metric finding

#### Scenario: approve refuses a draft without its metric {#verification/FR-1380/S4}
- **GIVEN** `metric_from: "2026-11-21"` and a valid draft created 2026-11-21 with no `metric:` line
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it refuses with `approve.no_metric`, and the draft's status and contract are unchanged
