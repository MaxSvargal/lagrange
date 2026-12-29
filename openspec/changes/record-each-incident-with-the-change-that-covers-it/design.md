## Context

`openspec/lessons.tsv` holds six tab-separated columns: date, signature,
source, cost in minutes, requirement, status
(`learn-from-each-incident`, design D1). Rows are appended, never edited,
and the file merges with `merge=union`. `mix lagrange.lessons add` takes a
signature, a source from `review`, `agent-correction` and `ci`
(`packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex:26`) and a cost,
and scrubs the signature. `Gatehouse.OpenSpec.Lessons` already resolves a
`guarded` row's requirement against the specs and open changes
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/lessons.ex:101`).
The loop's health items are keyed inbox rows with a kind, a change and
open and close times (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`).
The steward digest collects entries into one person item a day
(`packages/lagrange_loop/lib/lagrange/loop/steward/digest.ex:41`).

## Goals / Non-Goals

**Goals:** one tracked row per incident with its cause and its covering
change; a list of the ones without a change; a list of loop incidents
nobody recorded; the rule in the orchestrator's skill.

**Non-Goals:** writing drafts, a blocking gate, a new file or column.

## Decisions

- **D1. The incident log is the lessons ledger.** An incident is a row of
  `openspec/lessons.tsv` with source `incident`. Its signature is
  `incident[KIND:SUBJECT]: SYMPTOM; cause: CAUSE`, or `incident: SYMPTOM;
  cause: CAUSE` without `--item`. SYMPTOM and CAUSE are scrubbed as
  `verification/FR-1013` requires; `KIND:SUBJECT` must match
  `[a-z_]+:[A-Za-z0-9._-]+` and is written as given, so the loop can
  match it. The covering change is read from the requirement column:
  the change, open or archived, or the living spec that holds the
  requirement. *Alternative:* a new `openspec/incidents.tsv` with a
  change column. Rejected: a second append-only ledger with its own
  merge rule, reader and check, for rows the lessons ledger already
  shapes; a requirement id is more exact than a change name and survives
  an archive.
- **D2. Covering is an appended row.** `add` with the same SYMPTOM, CAUSE
  and item and `--covers ID` appends a row with the requirement and
  status `open`. An incident's state is its newest row. The archive of
  the covering change appends `guarded` as `verification/FR-1016` does
  for any lesson.
- **D3. The report puts the gap first.** `mix lagrange.lessons` prints
  `uncovered incidents:` with one line per incident whose newest row has
  requirement `-`, oldest first, with its age in hours, before the
  `recurred` signatures of `verification/FR-1015`. A covered incident
  prints its requirement and the change that holds it.
- **D4. The check resolves `--covers`.** `Gatehouse.OpenSpec.Lessons`
  finds an `incident` row whose requirement no living spec, open change
  or archived change holds, as it does for `guarded` rows. An uncovered
  incident is not a finding (D5).
- **D5. The loop lists what nobody recorded, without blocking.** `status`
  reads the repository's ledger when the file exists. It prints
  `incidents: K uncovered, oldest H h`, and one `warning:` line for each
  item of a kind in `health: [incident_kinds:]` (default `stall`,
  `no_output`, `base_red`, `stalled`, `orphaned`, `crashed`) opened in the
  last 7 days that stood `incident_hours` (default 4) or more, open or
  closed, with no incident row of its `KIND:SUBJECT` dated on or after
  the day the item opened (rows carry a date, not a time). SUBJECT is the item's change, else the repository's
  name. Each such item also gets one steward digest entry keyed
  `incident:KIND:SUBJECT`, so the digest never lists it twice.
- **D6. The rule lives in the skill.** `SKILL.md` gets one rule in "Holds
  and waits" and one step in "Proactive pass": record each incident the
  same day with `mix lagrange.lessons add ... --source incident`, then
  either draft a change whose first task is a failing test or check that
  would have caught it, or name the existing change that covers it, and
  record the requirement with `--covers`. `references/playbooks.md` gets
  the commands. The skill's name check (`ship-the-orchestrator-skill`)
  then proves each command it names exists.

## Risks / Trade-offs

- [A person retypes SYMPTOM and CAUSE for `--covers` and makes a new
  incident] -> `add` prints the uncovered incidents whose item matches
  and refuses a `--covers` row whose signature matches none when
  `--item` is given.
- [Warnings pile up for old items] -> the 7-day window; a row recorded
  late clears its warning.
- [Signatures with numbers lose them to scrubbing] -> the item key keeps
  the subject; the numbers belong in the covering change's evidence.

## Migration Plan

The 2026-11-19 incidents are recorded in this lane's first task, so the
ledger starts with real rows and their covering drafts. Rollback: the
rows stay; `incident_hours: nil` turns the status warnings off.

## Open Questions

- Should an uncovered incident older than a day fail `mix openspec.check`?
  Recommended: no; a warning in `status` and the digest. A gate that
  turns red for a process lapse stops every lane, including the one that
  would fix it.
- Should the watch append incident rows itself? Recommended: no; the
  ledger is a tracked file and the watch never commits. It lists the
  missing rows (D5).

## Reuse record

- `openspec/lessons.tsv`, `Gatehouse.Lessons.scrub/2`, `line/4`, `write/2`
  and `read/1`, and `mix lagrange.lessons add` (`verification/FR-1014`).
- The requirement resolution of `Gatehouse.OpenSpec.Lessons` for D4.
- The inbox items of the loop's health rules for D5, and
  `Lagrange.Loop.Steward.Digest.add/4` for its entries.
- The orchestrator skill and its name check (`ship-the-orchestrator-skill`).
- Considered and not used: the class key of
  `turn-each-fixed-failure-into-a-guard` (`verification/FR-1167`), which
  groups gate failures, not incidents; the local journal of
  `verification/FR-1013`, which is untracked.

## Forward review

### Related changes

- `learn-from-each-incident` (archived): owns the ledger this change
  writes to.
- `ship-the-orchestrator-skill` (approved, 6 of 12): owns `SKILL.md`; this
  change adds two sentences and a playbook entry through its name check.
  No edit of its spec.
- `raise-an-item-when-running-loops-commit-nothing` (draft, this lane):
  its `no_output` kind is in the default `incident_kinds`; until it lands
  the kind matches no item.
- `steward-the-loop-host-by-a-written-policy` (approved): owns the digest;
  this change adds entries through its existing call.
- `raise-an-unseen-item-past-its-age` (draft): raises the item itself;
  this change records the incident behind it.

### Options

Two-way door: one source value, three flags, a report section and a
status section. Nothing is written but ledger rows a person asks for.

### Load and time budget

`status` reads one TSV file and the items of 7 days; on 2026-11-19 the
ledger is empty and the items number in the tens.

### Complexity

O(ledger rows + items in 7 days) per `status`.

### Resource bounds

One digest entry per unrecorded `KIND:SUBJECT`; one warning line each.

### Recursion and re-entry

None.

### Failure and degraded mode

Without `openspec/lessons.tsv`, `status` prints no `incidents:` line and
`add` refuses as today. An unreadable row is skipped with one `warning:`.

### Security and tenancy

Signatures are scrubbed; an item key holds only a kind and a change or
repository name.

### Public interface

Source `incident`; flags `--cause`, `--item`, `--covers`; settings
`incident_hours`, `incident_kinds`; `status` words; a check finding.
Additive.

### Observability

The report, the `incidents:` line, its warnings and the digest entries.

### Second and third step

A weekly figure of incidents per kind and their time to cover, in the
weekly report; a steward policy entry that drafts the record line for a
person to confirm.

### Grounding

`packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex:26`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/lessons.ex:101`,
`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`,
`packages/lagrange_loop/lib/lagrange/loop/steward/digest.ex:41`,
`lagrange@a1dceb4587:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:216`.
