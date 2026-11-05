## ADDED Requirements

### Requirement: `verification/FR-1065` - the person's open items are derived from the repository

`mix gatehouse.openspec.person` SHALL print the open items that belong to
the person, computed from the files of the `.gatehouse.exs` root and never
from a hand-kept list, grouped by type in the order `approve`, `scr`,
`protected-edit`, `external-action`, `ownership`, `deadline`. Each item
SHALL carry an id, its type, its anchor (a path, or a path and a fragment),
the reason, the recommendation its anchor states (a line starting
`Recommended:`) or none, one command, and a due date when the anchor
names one. The id SHALL be the first eight hex digits of the SHA-256 of
the type and the anchor, so it holds while the anchor stays. `--json`
SHALL print the same items as a JSON object whose `items` list holds
each item with the keys `id`, `type`, `anchor`, `reason`,
`recommendation`, `command`, `due` and `covers`. A draft whose
`Gatehouse.OpenSpec.Escalation.reasons/3` is not empty SHALL be an
`approve` item anchored at its folder, with the reasons and the command
`mix gatehouse.openspec.approve <change> --commit`; its recommendation is
the first `Recommended:` line of its `proposal.md`, else of its
`design.md`.

#### Scenario: a draft the orchestrator may not approve is listed {#verification/FR-1065/S1}
- **WHEN** a draft change is `blast_radius: critical` and the command runs
- **THEN** it lists an `approve` item anchored at the change's folder whose reason names `blast_radius: critical` and whose command is `mix gatehouse.openspec.approve <change> --commit`

#### Scenario: a draft the orchestrator may approve is not listed {#verification/FR-1065/S2}
- **WHEN** a draft change is `blast_radius: contained` and its proposal names everything its proposed contract does
- **THEN** the command lists no item for it

#### Scenario: ids hold and the JSON carries every field {#verification/FR-1065/S3}
- **WHEN** the command runs twice over the same tree, and once with `--json`
- **THEN** each item has the same eight-hex-digit id in both runs, the JSON item carries exactly the eight keys, and two items with different anchors have different ids

### Requirement: `verification/FR-1066` - an SCR waiting for its answer is an item

A file under `changes/*/scr/` SHALL be an `scr` item until it holds a
line starting `Decision:` with text, or a `Status:` line whose value
starts with `accepted`, `rejected`, `withdrawn`, `superseded` or
`applied`. Its reason SHALL be its title line, its due date the date of a
`Due:` line, and its command SHALL append
`Decision: accepted as recommended, <date>` to the file when it states a
recommendation, or open it in `$EDITOR` when it does not. An SCR or a
patch whose `Covers: <anchor>` lines name the anchors of other items
SHALL absorb them: those items are not listed, and the covering item
takes their type when they share one, the earliest due date, and their
ids in `covers`.

#### Scenario: an open SCR carries its recommendation and a decision command {#verification/FR-1066/S1}
- **WHEN** an SCR holds a title, a `Recommended:` line and a `Due:` line, and no decision line
- **THEN** it is an `scr` item with the title as its reason, the recommendation, the due date and a command appending a `Decision:` line to its path

#### Scenario: an answered SCR drops out {#verification/FR-1066/S2}
- **WHEN** one SCR holds a `Decision:` line, a second a `Status: accepted ...` line and a third `Status: open.`
- **THEN** only the third is listed

#### Scenario: a Covers line folds the covered item {#verification/FR-1066/S3}
- **WHEN** an SCR's `Covers:` line names the anchor of an attended task
- **THEN** one item is listed, anchored at the SCR, with the task's type, the SCR's recommendation and the task's id in `covers`

### Requirement: `verification/FR-1067` - attended tasks and waiting patches are items

An unticked task of an open change SHALL be an item when its text starts
with `(attended`, `Attended` or `{person:`, or when it sits under a
heading marked `(attended)`, unless its text names the file of a listed
SCR or patch. It SHALL be a `protected-edit` when its text names
`.gatehouse.exs`, `.githooks/`, `openspec/specs/`, a `contract.yaml`
outside `proposed/`, `principles.md` or `openspec/config.yaml`, and an
`external-action` otherwise. Its anchor SHALL be `<tasks.md>#<number>`,
its recommendation the `Recommended:` line and its command the
`Command:` line indented under it. A `.patch` or `.diff` at a change
folder's top or under its `patches/` SHALL be a `protected-edit` item
with the command `git apply <path>` until `git apply --reverse --check`
accepts it.

#### Scenario: attended tasks are listed by kind {#verification/FR-1067/S1}
- **WHEN** a change has an unticked attended task naming `.gatehouse.exs` with a `Recommended:` note, a ticked attended task, an `Attended (person):` task, an unmarked task, a `{person:` task naming a listed SCR, and a task under a `(attended)` heading
- **THEN** the first is a `protected-edit` with its recommendation, the third and the last are `external-action` items, and the others are not listed

#### Scenario: a patch is listed until it is applied {#verification/FR-1067/S2}
- **WHEN** a change's `patches/` holds a patch that applies to the tree, and then the patch is applied
- **THEN** it is first a `protected-edit` item with its preamble's recommendation and `git apply <path>`, and then it is not listed

### Requirement: `verification/FR-1068` - unowned citations and near debt dates are items

Each namespace whose citations `Gatehouse.OpenSpec.CitedIds.unheld/1`
returns SHALL be an `ownership` item anchored at `<cited file>#<namespace>`
(`cited#<namespace>` with no `cited:` setting), naming the count of
citations and of distinct ids. Each `debt: true` ratchet file of the
`bookkeeping:` section with rows whose `until:` date falls within the
window SHALL be a `deadline` item anchored at the file, naming the row
count, the owners and the first and last dates, with the first date as
its due date. The window SHALL be 90 days from today, or `--within`
days.

#### Scenario: an unowned namespace is an item {#verification/FR-1068/S1}
- **WHEN** a tracked source file cites two ids of a namespace no spec holds
- **THEN** one `ownership` item names 2 citations of 2 ids of that namespace

#### Scenario: debt rows within the window form one deadline item {#verification/FR-1068/S2}
- **WHEN** a debt file holds rows ending in 74, 86 and 208 days, and the command runs with the default window and then with `--within 30`
- **THEN** the first run lists one `deadline` item counting two rows with the earliest date as due, and the second lists none
