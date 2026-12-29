## Why

The two stalls of 2026-11-19 (RESHER committing nothing since 2026-11-15,
twelve Lagrange loops waiting a day for a warm slot) were each the second
or later stall of their kind that month: `say-why-the-loop-stalls`
(2026-11-11), `fill-a-loop-hosts-slots-found-on-1117` and
`fix-four-loop-stall-causes-found-on-1118` were each drafted after a stall
someone noticed by hand. Whether an incident got a change depended on
whoever was watching. Nothing records that an incident happened, what
caused it, or which change covers it, so nothing can list the ones that
were dropped.

The repository has the pieces. `openspec/lessons.tsv` is a committed,
append-only ledger of lessons with a requirement column and statuses
(`verification/FR-1014` to `verification/FR-1016`); `mix lagrange.lessons
add` writes a row for a review or an agent correction, from a fixed list
of sources
(`packages/lagrange_gen/lib/mix/tasks/lagrange.lessons.ex:26`). The loop
opens health items for stalls, red bases, crashes and parked failures
through `Lagrange.Loop.Inbox.alert/3`
(`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:50`). The orchestrator
skill turns findings into drafts in its proactive pass
(`lagrange@a1dceb4587:packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md:216`)
but says nothing about incidents. No ledger row, check or status line
connects an incident to its change.

## What Changes

- **An incident is a ledger row (`verification/FR-1366`).** `mix
  lagrange.lessons add SYMPTOM --source incident --cause CAUSE --cost MIN`
  appends one row to `openspec/lessons.tsv`, its signature
  `incident[KIND:SUBJECT]: SYMPTOM; cause: CAUSE` with an optional
  `--item KIND:SUBJECT` naming the loop item it came from. `--covers ID`
  names the requirement of the change that covers it: a new draft's
  requirement with a failing test or check, or an existing change's. A
  later `add` of the same incident with `--covers` appends the covered
  row; no row is edited. An incident row needs a cause.
- **Uncovered incidents are listed first (`verification/FR-1367`).**
  `mix lagrange.lessons` prints `uncovered incidents:` before everything
  else: each incident whose newest row names no requirement, with its
  age. Covered ones print the change that holds the requirement.
  `mix openspec.check` finds an incident row whose requirement no spec,
  open change or archive holds.
- **`status` and the steward digest list what is missing
  (`coding-loop/FR-585`).** `mix lagrange.loop status` prints an
  `incidents:` line with the uncovered count and the oldest age, and one
  `warning:` line for each health item (`stall`, `no_output`,
  `base_red`, `stalled`, `orphaned`, `crashed`) that stood
  `health: [incident_hours:]` (default 4) or more in the last 7 days with
  no incident row naming its kind and subject. The steward digest gets
  one entry for each.
- **The orchestrator skill states the rule.** Every incident (a stall, a
  red train, a gate bypass, a loop stuck over `incident_hours`) gets,
  the same day, an incident row and either a draft change with a failing
  test or check that would have caught it, or a note naming the existing
  change that covers it, recorded with `--covers`. The rule goes into
  `SKILL.md`'s proactive pass and holds check, and
  `references/playbooks.md` gets the steps.

## Non-Goals

- Writing the draft. The orchestrator drafts it as today; this change
  records and lists, and never writes a change or commits.
- A blocking gate on an uncovered incident. A missed same-day rule is a
  `warning:` line and a digest entry, never a refused commit; a gate that
  goes red for a process lapse would stop every lane.
- Promotion by count. Gate failures keep `verification/FR-1015`'s
  promotion; an incident is recorded by a person or an agent when it
  happens, with no threshold.
- Class keys for failures (`turn-each-fixed-failure-into-a-guard`) and
  the weekly report (`report-cost-speed-and-quality-each-week`).

## Already Covered, Not Repeated

- `learn-from-each-incident` (archived 2026-11-15): the ledger file, its
  six columns, union merge, scrubbing, `add`, the `guarded` status at
  archive (`verification/FR-1016`) and the check that a guarded row's
  requirement resolves. This change adds a source and a report; it adds
  no column.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gate-lessons`: `verification/FR-1366` and `verification/FR-1367`
  (added).
- `coding-loop`: `coding-loop/FR-585` (added).

## Metric

- Incidents with no covering change after a day: unknown before this
  change, at least 2 on 2026-11-19 (the two stalls above, observed).
  Target 0, read from `status`.
- Health items standing 4 h or more with no incident row, per week:
  counted by `status` from the first week.

## Impact

- `lagrange_gen`: `mix lagrange.lessons` (`incident` source, `--cause`,
  `--item`, `--covers`, the report).
- `gatehouse`: `Gatehouse.Lessons` (the incident signature, newest row
  per incident).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.Lessons` (an incident row's
  requirement resolves); the orchestrator skill and its playbook text.
- `lagrange_loop`: `Lagrange.Loop.Status` (the `incidents:` line and
  warnings), `Lagrange.Loop.Steward.Digest` (one entry per unrecorded
  incident), `Lagrange.Loop.Config` (`health: [incident_hours:]`).
- No resource module and no host role. A product opts in as today, by
  committing `openspec/lessons.tsv`.
