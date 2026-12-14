## ADDED Requirements

### Requirement: `verification/FR-9148` - an open SCR that names a task makes it unready

`Gatehouse.OpenSpec.Ready` SHALL report a finding of kind `:scr` and level `:error` for each open task of a change that an SCR under that change's `scr/` names, unless the SCR is accepted or applied by the rule of `verification/FR-1135`, or carries `Status:` `rejected`, `withdrawn` or `superseded`. An SCR SHALL name a task through either of these:
- a `Covers: tasks.md#N` line;
- a line starting `Tasks:`, or a header listed in the product setting `scr: [task_headers:]`, whose comma-separated items are task ids or ranges `A.B-C.D`. A range names every task id from `A.B` to `C.D` inclusive in `(group, number)` order, across groups.

The finding's message SHALL name the SCR file. An SCR that names no task by either form SHALL be reported as a warning of kind `:scr_unread`.

#### Scenario: a range across groups names a later task {#verification/FR-9148/S1}
- **GIVEN** a change with open tasks 1.2, 3.4 and 14.1 and an SCR `scr/001-x.md` with no `Status:` line and the line `Tasks: 1.2-13.2`
- **WHEN** readiness runs
- **THEN** it reports `:scr` errors for 1.2 and 3.4, each naming `scr/001-x.md`, and none for 14.1

#### Scenario: an accepted SCR names nothing {#verification/FR-9148/S2}
- **GIVEN** the same change, and the SCR also says `Status: accepted`
- **WHEN** readiness runs
- **THEN** it reports no `:scr` finding

#### Scenario: the Covers form and an unread SCR {#verification/FR-9148/S3}
- **GIVEN** an open SCR with `Covers: tasks.md#2.1`, and a second open SCR whose tasks are listed only as prose bullets
- **WHEN** readiness runs
- **THEN** it reports an `:scr` error for 2.1 and a `:scr_unread` warning naming the second SCR
