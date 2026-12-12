## ADDED Requirements

### Requirement: `verification/FR-9162` - a product's every Ash action is called from a screen or listed

The shipped source rule `Gatehouse.SourceRules.UiReachability` SHALL run when a product's `.gatehouse.exs` names it in `source_rules: [modules:]` and gives a `source_rules: [ui_reachability:]` section, and SHALL report nothing without that section. Over the app's compiled bytecode it SHALL walk calls from the screen entry points: the callbacks and `live_session` `on_mount/4` hooks of each LiveView route and the public functions of each other GET route's plug, outside the `excluded:` prefixes and outside modules compiled from `test/`, and from a reached module literal into a live component's callbacks and a Reactor saga's steps. Each action of the app's `:ash_domains` that no reached function calls and no exemption row lists SHALL be a finding naming `Resource#action`, its resource's file and the fix.

#### Scenario: an action no screen calls {#verification/FR-9162/S1}
- **GIVEN** a fixture product whose `Customer#register` is called from a LiveView's `handle_event/3` and whose `Customer#merge` is called from nowhere
- **WHEN** the rule runs
- **THEN** it names `UiReach.Customer#merge` at `lib/ui_reach.ex` and not `UiReach.Customer#register`

#### Scenario: off without its section {#verification/FR-9162/S2}
- **GIVEN** a `.gatehouse.exs` with no `ui_reachability:` section
- **WHEN** the source rules run with the module listed
- **THEN** the rule reports nothing

### Requirement: `verification/FR-9163` - a screen derived from a UI declaration reaches its actions and its route

A UI declaration, a Spark DSL module with an `sdui` section on a resource or for one (`for_resource:`), that a reached function names SHALL reach each action it targets: an entity's `target: {:ash_action, a}`, an intent's own name when it has no target, an entity's `action:` and `read_action:`, a view's default action by its name (`index` and `show` read, `new` creates, `edit` updates) and a form field's relationship read (its `read_action:`, else the destination's primary read), each when the resource has it. A LiveView whose `mount/3` names a UI declaration SHALL count as a reached route.

#### Scenario: a declared action is reached {#verification/FR-9163/S1}
- **GIVEN** a fixture resource whose `sdui` section holds `ui_intent :cancel`, `ui_intent :dispatch, target: {:ash_action, :ship}`, `view :index, read_action: :search`, `view :new` and a field on `customer` with `read_action: :lookup`, and a LiveView whose `mount/3` names it
- **WHEN** the rule runs
- **THEN** none of `cancel`, `ship`, `search`, `create` and `Customer#lookup` is named, and no screen code calls them

#### Scenario: a derived screen's route is reached {#verification/FR-9163/S2}
- **GIVEN** that LiveView on `/orders`, with no navigation path and no link to it
- **WHEN** the rule runs
- **THEN** `route /orders` is not named

### Requirement: `verification/FR-9164` - every LiveView route is reachable from the navigation

A LiveView route SHALL be reached from `/`, the `navigation:` paths, the `public` rows and the derived screens, through each reached route's screen module, its hooks, the modules of the screens' namespace it calls or names, and their `~p` links. A LiveView route not reached and not listed SHALL be a finding naming it; a navigation path no route serves SHALL be a finding naming it.

#### Scenario: an island of screens {#verification/FR-9164/S1}
- **GIVEN** `/` linking `/customers/new`, two screens `/island/a` and `/island/b` linking only each other, and `/customers/:id` linked from nowhere
- **WHEN** the rule runs with no navigation paths
- **THEN** it names `route /island/a`, `route /island/b` and `route /customers/:id`, and not `route /customers/new`

#### Scenario: a navigation path {#verification/FR-9164/S2}
- **WHEN** the navigation paths are `/customers/7` and `/nowhere`
- **THEN** `route /customers/:id` is not named, and `/nowhere` is named as a path no route serves

### Requirement: `verification/FR-9165` - the exemption rows are the product's data, checked by the platform

The rows SHALL be the product's `*.txt` files under the section's `exemptions:` directory (default `config/ui_reachability`), one `<target> | <kind> | <proof> | <reason>` per line, the target `Module#action`, `route <path>` or `task <name>`. The rule SHALL name, at its file and line: a malformed row, a repeated target, a target that does not exist, a row whose target a screen already reaches, a `debt` row whose proof is no open change, a `debt` row the base's rows do not hold, and a row whose kind's proof does not hold (`operator`: the named task reaches the action; `called_by`, `background`, `system`: the named module reaches it; `dispatch`: the module holds an unresolved call by that name; `loaded`, `library`, `api_only`: the relationship, extension or JSON API route exists). Each `Mix.Tasks.*` module compiled from `lib/` and each public function of `release:` without a row SHALL be named. A new row other than `debt` SHALL be reported, not failed.

#### Scenario: the rows are checked {#verification/FR-9165/S1}
- **GIVEN** rows for a task-proven `operator` action, an `operator` task, a `public` route, a `debt` row for an action a screen reaches, a `debt` row for an unreached action that the base does not hold, a `debt` row naming no open change, an unproven `dispatch` row, a row for an action the resource lacks and a row of two columns at line 10
- **WHEN** the rule runs against a base with no rows
- **THEN** the first three are not named, and the others are named as stale, added debt, unknown change, unproven, unknown target and malformed at line 10

#### Scenario: an unlisted task {#verification/FR-9165/S2}
- **GIVEN** `Mix.Tasks.UiReach.Purge` compiled from `lib/` and no row for it
- **WHEN** the rule runs
- **THEN** it names `task Mix.Tasks.UiReach.Purge`
