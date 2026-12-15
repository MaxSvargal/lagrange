## ADDED Requirements

### Requirement: `coding-loop/FR-10153` - a claim locks the change's own files and a glob's directory

`Lagrange.Loop.Locks.claim/2` SHALL read a path an open task names as a file of the change's own directory, and lock `openspec/changes/<change>/<path>`, when the path's first segment is no entry of the repository root and is one of `scr`, `specs`, `proposed`, `notes`, `contract` or an entry of the change's directory. It SHALL lock a path holding a wildcard (`*`, `?`, `[`) by the directory before the first segment that holds one, and lock nothing for a path whose first segment holds one. Other paths SHALL keep their root-relative `path:` lock under `coding-loop/FR-402`.

#### Scenario: change-relative paths do not collide {#coding-loop/FR-10153/S1}
- **GIVEN** a repository root holding `lib` and `docs`, and changes `24-a` and `25-b` each with an open task naming `scr/` and `notes/legal-sources.md`
- **WHEN** their claims are derived and compared
- **THEN** `24-a` holds `path:openspec/changes/24-a/scr` and `path:openspec/changes/24-a/notes/legal-sources.md`, no `path:scr`, and the two claims do not conflict

#### Scenario: a glob claims its directory {#coding-loop/FR-10153/S2}
- **GIVEN** change A naming `lib/resher/purchasing/**` and change B naming `lib/resher/purchasing/order.ex`
- **WHEN** their claims are derived and compared
- **THEN** A holds `path:lib/resher/purchasing`, and A and B conflict on that prefix

### Requirement: `coding-loop/FR-10154` - a contract takes no run-wide migration lock

`Lagrange.Loop.Locks.of/2` SHALL give a change's contract `shape:` locks for the resources it lists `modified` or `removed` and `exclusive` for an exclusive change, and SHALL NOT give a run-wide `migration` lock: two changes that add or change different resources run side by side, and the serial landing orders their migrations. This replaces the migration lock of `coding-loop/FR-016` (SCR-002 of `start-a-loop-when-a-change-is-approved`).

#### Scenario: two changes that both migrate start {#coding-loop/FR-10154/S1}
- **GIVEN** approved changes C and D with no open dependency, whose contracts add `App.Stock.Lot` and `App.Ledger.Entry`
- **WHEN** the watch reads the base
- **THEN** it starts both C and D, and no waiting reason names a migration lock

### Requirement: `coding-loop/FR-10155` - a lock wait counts as a claim in the seat's idle causes

`Lagrange.Loop.Seat.cause/1` SHALL read a waiting reason by the watch's fixed prefixes before any word in it: "waiting on the ... held by", "waiting on an ... held by" and "waiting behind exclusive" as `claim`; a wait on the seat's target, the machine's limit, a share, a free slot or the host's order as `limit`; and "waiting on <change>" as `dependency`. A holder's path or a change's name SHALL NOT decide the cause.

#### Scenario: a gate loop's lock and a change named checks {#coding-loop/FR-10155/S1}
- **GIVEN** the reasons "waiting on the migration lock held by loop:/home/gate/loops/resher for change 24-x" and "waiting on 26-add-landed-costs-checks, a draft"
- **WHEN** the seat records its idle causes
- **THEN** the first counts as `claim` and the second as `dependency`
