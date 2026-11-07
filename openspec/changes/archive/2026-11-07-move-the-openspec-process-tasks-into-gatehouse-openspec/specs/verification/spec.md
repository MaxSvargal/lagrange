## MODIFIED Requirements

### Requirement: `verification/FR-058` — a platform proposal names its consumers

Every change whose `.openspec.yaml` has `status: draft` SHALL declare a
`level:` of `platform`, `product`, `structure` or `process`. A change at
`level: platform` SHALL have a `## Consumers` section in its
`proposal.md`. The section either lists at least two consumers, the first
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

## ADDED Requirements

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

### Requirement: `verification/FR-1073` - a change says whether it can be archived

`mix gatehouse.openspec.archive_ready <change>` SHALL exit 0 only when:
every task of the change is ticked; `openspec validate --strict` passes
for it; each MODIFIED or REMOVED requirement title exists in the living
spec; no ADDED title exists there already; no SCR under the change is
undecided; and `Gatehouse.OpenSpec.TaskLedger` finds no ticked task without
its required notes. Otherwise it SHALL exit 1 and print each reason. A
MODIFIED title that an unarchived change ADDs SHALL be reported naming that
change as the one to archive first. With `--verify` it SHALL also run the
task `archive_ready: [verify:]` names and fail on its non-zero exit; with
no such setting `--verify` SHALL fail saying so.

#### Scenario: a ready change {#verification/FR-1073/S1}
- **WHEN** a fixture change has every task ticked with its notes, validates, and modifies a title the living spec holds
- **THEN** the task exits 0

#### Scenario: a title that is not there yet {#verification/FR-1073/S2}
- **GIVEN** change `b` modifies a requirement that unarchived change `a` adds
- **WHEN** the task runs for `b`
- **THEN** it exits 1 naming the title and `a` as the change to archive first

#### Scenario: verify with no grader set {#verification/FR-1073/S3}
- **WHEN** `--verify` runs with no `archive_ready: [verify:]` setting
- **THEN** it exits 1 saying no grader is set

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
