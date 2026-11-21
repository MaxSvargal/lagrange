## ADDED Requirements

### Requirement: `verification/FR-1355` - every action of a product's domains is reached or written down

When a product sets `reachability:` in `.gatehouse.exs`, the reachability
check SHALL fail with `action_unreachable`, naming the resource and the
action, for each action of each domain the product's apps declare that no
entry point reaches over the compiled call graph and no row names. Entry
points SHALL be LiveView callbacks and `on_mount` hooks, live component
callbacks, public controller functions, the steps of a Reactor that an
entry point runs, and the screens of `verification/FR-1356`; a call SHALL
count through a code interface, an Ash builder naming a literal action, and
a `{module, function, args}` tuple. A compiled product module without
debug info SHALL fail the check as `no_debug_info` instead of being skipped.

#### Scenario: an action pressed from a page is reached {#verification/FR-1355/S1}
- **GIVEN** a fixture product whose LiveView `handle_event/3` calls a code interface function of action `:close`
- **WHEN** the check runs
- **THEN** `:close` is reached and no finding names it

#### Scenario: an action nobody calls fails {#verification/FR-1355/S2}
- **GIVEN** the fixture with action `:archive` that no module calls and no row names
- **WHEN** the check runs
- **THEN** it fails with `action_unreachable` naming the resource and `:archive`

#### Scenario: a caller no entry point reaches does not count {#verification/FR-1355/S3}
- **GIVEN** the fixture with a helper module that builds `Ash.Changeset.for_update(record, :archive)` and no entry point that calls the helper
- **WHEN** the check runs
- **THEN** it fails with `action_unreachable` for `:archive`

#### Scenario: an action run by a Reactor step a page starts is reached {#verification/FR-1355/S4}
- **GIVEN** the fixture whose LiveView runs a Reactor, and one step of that Reactor calls action `:post`
- **WHEN** the check runs
- **THEN** `:post` is reached

#### Scenario: a module without debug info fails {#verification/FR-1355/S5}
- **GIVEN** the fixture with one module compiled without debug info
- **WHEN** the check runs
- **THEN** it fails with `no_debug_info` naming that module

### Requirement: `verification/FR-1356` - a product declares its screens as data

`reachability: [screens: {M, :f, []}]` SHALL return a list with one entry
per screen, each holding the screen module, its routes as path and
LiveView module, its resource, and its declared actions as atoms of that
resource or `{resource, action}` pairs. Each declared action SHALL count
as called from a screen, and each declared route SHALL count as an entry
point, reached when `verification/FR-1357` reaches its path. The check
SHALL fail with `screen_unknown` for a declared action the resource does
not have, a declared path no router serves, or a LiveView module the
router does not mount at that path. A row naming an action or route a
declared screen already covers SHALL fail as `row_stale`.

#### Scenario: a declared action needs no row {#verification/FR-1356/S1}
- **GIVEN** a fixture product whose screens function declares `{Order, :approve}` on a screen whose path navigation lists, and no code calls `:approve`
- **WHEN** the check runs
- **THEN** `:approve` is reached and no row is required

#### Scenario: a declared action the resource lacks fails {#verification/FR-1356/S2}
- **GIVEN** the screens function declares `{Order, :aprove}`
- **WHEN** the check runs
- **THEN** it fails with `screen_unknown` naming `Order` and `:aprove`

#### Scenario: a declared path the router does not serve fails {#verification/FR-1356/S3}
- **GIVEN** the screens function declares path `/orders/board` and no router serves it
- **WHEN** the check runs
- **THEN** it fails with `screen_unknown` naming `/orders/board`

#### Scenario: a row for a declared action is stale {#verification/FR-1356/S4}
- **GIVEN** the fixture of S1 and an `operator` row for `Order.approve`
- **WHEN** the check runs
- **THEN** it fails with `row_stale` naming the row's file and line

### Requirement: `verification/FR-1357` - every live route is reached from navigation

The check SHALL reach live routes from `/`, from each path the
`navigation:` function returns, and from routes with a `public` row, and
SHALL follow every verified route a reached page's modules link to. It
SHALL fail with `route_unreachable` for a live route no path reaches and no
row names, and with `navigation_path_unknown` for a navigation path no
router serves. Paths under a `skip_paths:` prefix SHALL be neither checked
nor followed.

#### Scenario: a page linked from a navigation page is reached {#verification/FR-1357/S1}
- **GIVEN** a fixture router with `/orders` in navigation and `/orders/:id` linked only from the `/orders` LiveView
- **WHEN** the check runs
- **THEN** `/orders/:id` is reached

#### Scenario: an island fails {#verification/FR-1357/S2}
- **GIVEN** the fixture with a live route `/orders/import` that no reached page links to, not in navigation and with no row
- **WHEN** the check runs
- **THEN** it fails with `route_unreachable` naming `/orders/import`

#### Scenario: a navigation path no router serves fails {#verification/FR-1357/S3}
- **GIVEN** the navigation function returns `/reports` and no router serves it
- **WHEN** the check runs
- **THEN** it fails with `navigation_path_unknown` naming `/reports`

#### Scenario: a skipped prefix is not checked {#verification/FR-1357/S4}
- **GIVEN** `skip_paths: ["/dev"]` and a live route `/dev/mailbox` no page links to
- **WHEN** the check runs
- **THEN** no finding names `/dev/mailbox`

### Requirement: `verification/FR-1358` - every operator task is declared

The check SHALL fail with `task_undeclared` for each mix task module the
product's own apps compile, and each public function of the module named
by `release:`, that no `operator` row names.

#### Scenario: a product mix task without a row fails {#verification/FR-1358/S1}
- **GIVEN** a fixture product app that compiles `Mix.Tasks.Fixture.Reindex` and no row names it
- **WHEN** the check runs
- **THEN** it fails with `task_undeclared` naming `fixture.reindex`

#### Scenario: a release function without a row fails {#verification/FR-1358/S2}
- **GIVEN** `release: Fixture.Release` with public function `migrate/0` and no row
- **WHEN** the check runs
- **THEN** it fails with `task_undeclared` naming `Fixture.Release.migrate/0`

### Requirement: `verification/FR-1359` - each row states a kind its proof settles

A row SHALL be one line `<target> | <kind> | <proof> | <reason>` in a file
under the `rows:` directory, its kind one of those the target's type
allows (action: `background`, `called_by`, `system`, `dispatch`, `loaded`,
`library`, `api_only`, `operator`, `debt`, `planned`; route: `public`,
`debt`, `planned`; task: `operator`), and its reason at least ten
characters; any other line SHALL fail as `row_malformed`. A row whose
target the product does not declare SHALL fail as `row_unknown_target`,
and a row whose target is reached without it SHALL fail as `row_stale`.
A row of kind `background`, `called_by`, `dispatch`, `loaded`, `library`,
`api_only` or `operator` whose proof the compiled code does not settle
SHALL fail as `row_via_unproven`.

#### Scenario: a row with three columns fails {#verification/FR-1359/S1}
- **GIVEN** a row `Order.archive | system | nightly cleanup`
- **WHEN** the check runs
- **THEN** it fails with `row_malformed` naming the file and line

#### Scenario: a kind the target type does not allow fails {#verification/FR-1359/S2}
- **GIVEN** a row for a live route with kind `background`
- **WHEN** the check runs
- **THEN** it fails with `row_malformed`

#### Scenario: a row for an action that does not exist fails {#verification/FR-1359/S3}
- **GIVEN** a row for `Order.purge`, and `Order` has no action `:purge`
- **WHEN** the check runs
- **THEN** it fails with `row_unknown_target`

#### Scenario: a row for a reached action is stale {#verification/FR-1359/S4}
- **GIVEN** a `system` row for `Order.close`, and a LiveView calls `:close`
- **WHEN** the check runs
- **THEN** it fails with `row_stale`

#### Scenario: a background row with no trigger fails {#verification/FR-1359/S5}
- **GIVEN** a `background` row for `Order.expire` whose proof names a trigger the resource does not declare
- **WHEN** the check runs
- **THEN** it fails with `row_via_unproven`

#### Scenario: a called_by row whose caller is reached passes {#verification/FR-1359/S6}
- **GIVEN** a `called_by` row for `Stock.reserve` whose proof is `Order.submit`, and `Order.submit` is reached and its change calls `:reserve`
- **WHEN** the check runs
- **THEN** no finding names the row

### Requirement: `verification/FR-1360` - the debt ratchet only falls

A `debt` row SHALL name in its proof a change that is open in the tree,
else it SHALL fail as `row_unknown_change`. A `debt` row whose target had
no `debt` row at the base SHALL fail as `debt_added`, whatever the count.
The check SHALL count `debt` rows as `ui-debt` and `operator` and
`public` rows as `ui-human-exemptions`, and SHALL fail when either count
exceeds its ceiling file. Each row whose target had no row of the same
kind at the base SHALL be printed as a note naming its file, line and
kind, and the step SHALL end green with them.

#### Scenario: debt naming an archived change fails {#verification/FR-1360/S1}
- **GIVEN** a `debt` row whose proof names a change that exists only under `openspec/changes/archive/`
- **WHEN** the check runs
- **THEN** it fails with `row_unknown_change`

#### Scenario: a new debt row fails even when debt fell {#verification/FR-1360/S2}
- **GIVEN** a base with debt rows for `A.x` and `B.y`, and a tree that removes both and adds a debt row for `C.z`
- **WHEN** the check runs
- **THEN** it fails with `debt_added` naming `C.z`

#### Scenario: debt over its ceiling fails {#verification/FR-1360/S3}
- **GIVEN** a `ui-debt` ceiling of 1 and two debt rows, both present at the base
- **WHEN** the check runs
- **THEN** it fails naming `ui-debt`, the count 2 and the ceiling 1

#### Scenario: a new exemption is a note, not a failure {#verification/FR-1360/S4}
- **GIVEN** a tree that adds an `operator` row for a new mix task, within the `ui-human-exemptions` ceiling
- **WHEN** the check runs
- **THEN** it passes and prints a note naming the row's file, line and kind `operator`

### Requirement: `verification/FR-1361` - an open change's planned screens are written as planned

A `planned` row SHALL name in its proof `<change>#<task>`, where the
change is open with status `approved` or `in-progress` at the base and
in the tree,
and the task exists in that change's `tasks.md` at the base and is not
ticked in the tree. A `planned` row SHALL fail as `planned_task_done` once
its task is ticked, as `planned_change_closed` once its change is
archived, missing or of another status, as `planned_task_unknown` when the task
is not in the change's `tasks.md` at the base, and as `planned_relabelled`
when its target had a row of another kind at the base. The check SHALL
count `planned` rows as `ui-planned`, print the count per change, and
SHALL NOT count them toward `ui-debt` or `debt_added`; a product without
change facts SHALL fail each `planned` row as `planned_unsupported`.

#### Scenario: planned rows for an approved change's open tasks pass {#verification/FR-1361/S1}
- **GIVEN** an approved change whose `tasks.md` at the base has open task `4.2`, a `ui-debt` ceiling of 1, and a tree that adds 90 actions with a `planned` row each naming `<change>#4.2`
- **WHEN** the check runs
- **THEN** it passes, prints `ui-planned` 90 for that change, and reports no `debt_added`

#### Scenario: a ticked task's planned row fails {#verification/FR-1361/S2}
- **GIVEN** the fixture of S1 where the tree ticks task `4.2` and keeps the rows
- **WHEN** the check runs
- **THEN** it fails with `planned_task_done` naming each row still planned

#### Scenario: an archived change's planned row fails {#verification/FR-1361/S3}
- **GIVEN** a `planned` row naming a change that the tree has archived
- **WHEN** the check runs
- **THEN** it fails with `planned_change_closed`

#### Scenario: a draft change cannot plan {#verification/FR-1361/S4}
- **GIVEN** a `planned` row naming a change whose status is `draft`
- **WHEN** the check runs
- **THEN** it fails with `planned_change_closed`

#### Scenario: a task added in the same diff cannot plan {#verification/FR-1361/S5}
- **GIVEN** a `planned` row naming task `9.1`, which the tree adds to the change's `tasks.md` and the base does not hold
- **WHEN** the check runs
- **THEN** it fails with `planned_task_unknown`

#### Scenario: old debt cannot be relabelled as planned {#verification/FR-1361/S6}
- **GIVEN** a base with a `debt` row for `A.x`, and a tree whose row for `A.x` has kind `planned`
- **WHEN** the check runs
- **THEN** it fails with `planned_relabelled` naming `A.x`
