## Why

A product can declare an Ash action that no person can ever run: no screen
calls it, no route leads to its screen, no job or other action calls it. The
gates pass, the action ships, and nobody finds out until a user looks for the
button. RESHER built its own gate for this (968 lines, 320 reason rows in
12 files; its row kinds at `resher@38fe0746bf89:tools/gates/ui_reachability.ex:36`
and its debt ratchet at `resher@38fe0746bf89:tools/gates/ui_reachability.ex:744`).
Axonn and Reelsberry have none. By
the owner's rule a capability every product needs is built in Lagrange, and
the product keeps only its own part: its screens, its navigation and its
rows.

The product version has one known hole. A lane that lands backend actions
whose screens come in later tasks of the same open change has no honest
row to write. The only fitting kind is `debt`, and the debt ratchet refuses
every new debt row. On 2026-11-19 a RESHER lane hit this with 90 new debt
rows against a ceiling of 1. Either the ratchet is loosened for everyone, or
the lane mislabels the rows. This change gives that case its own row kind,
bound to an open task, and leaves the ratchet as tight as it is.

## What Changes

- **Every action of a product's domains is proven reachable or written
  down.** The gate walks from the entry points a person or the system
  starts (LiveView callbacks, `on_mount` hooks, live component callbacks,
  controller actions, Reactor steps, jobs) over the compiled call graph to
  each Ash action. An action no entry point reaches and no row names
  fails as `action_unreachable` (`verification/FR-1355`).
- **A product declares its screens as data.** A new `.gatehouse.exs` key,
  `reachability: [screens: {M, :f, []}]`, returns one entry per screen:
  its module, its routes (path and LiveView), its resource and its
  declared actions. Each declared `{resource, action}` counts as called
  from a screen, and each declared route is an entry point. A declared
  screen needs no row (`verification/FR-1356`).
- **Every live route is reached from navigation.** Routes are reached from
  the product's navigation, public rows and the verified links between
  pages. A route no path leads to fails as `route_unreachable`, and a
  navigation path no router matches fails as `navigation_path_unknown`
  (`verification/FR-1357`).
- **Every operator task is declared.** Each mix task the product ships
  and each function of its release module has a row (`verification/FR-1358`).
- **Rows have one format and each kind its proof.** `<target> | <kind> |
  <proof> | <reason>`, with the action kinds `background`, `called_by`,
  `system`, `dispatch`, `loaded`, `library`, `api_only`, `operator`,
  `debt` and `planned`, the route kinds `public`, `debt` and `planned`, and
  the task kind `operator`. The gate checks each proof and fails a row
  that is malformed, names an unknown target, proves nothing or is no
  longer needed (`verification/FR-1359`).
- **The debt ratchet stays.** A debt row names an open change. A debt row
  new against the base fails as `debt_added`, even when the count fell.
  `ui-debt` and `ui-human-exemptions` are held against ceiling files, and
  each new non-debt row is printed as a note for review
  (`verification/FR-1360`).
- **Planned screens get their own kind.** A `planned` row names an open
  task of an approved change: `<change>#<task>`. It is counted as
  `ui-planned` and printed per change, and it is never `debt_added`. It
  fails once its task is ticked, its change is archived or is not
  approved, or the task did not exist at the base. A target that had any
  other row at the base cannot become `planned` (`verification/FR-1361`).

## Non-Goals

- Proving that a button is shown, enabled or permitted for a role. The
  screen suite of `derive-a-products-tests-from-its-declarations`
  (`verification/FR-1237`) and the derived access matrix cover that.
- Proving that a `system`, `library` or `operator` row really needs no
  screen. The reason column is read by a person; the gate proves only
  that the stated mechanism exists.
- Following dynamic calls (`apply/3` with a computed module, a module held
  in a variable). They are unreachable unless a row says why.
- Proving links precisely. A link counts at module level: a module that
  links to a page reaches it, whichever clause renders the link.
- A screen DSL. `LagrangeWeb.Screen` was removed (the archived
  `remove-the-record-screen`); `screens:` is plain data the product
  builds.
- Running the gate in `mix precommit`. It runs in `mix prepush` and the
  landing run (design, D6).
- Moving RESHER, Axonn or Reelsberry onto it. Each product does that in
  its own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1355` to `FR-1361`.

## Impact

- `gatehouse`: an Ash-free reachability core: the row reader, the walk
  over a facts map, the per-kind proofs, the ratchet, the counts and the
  notes, as one `Gatehouse.Check`. No new runtime dependency.
- `lagrange_test_kit`: the collector that builds the facts map from a
  product's compiled code: domains, actions, code interfaces, LiveViews,
  live components, controllers, routers, Reactor steps, AshOban
  triggers, AshJsonApi routes, the navigation and the screens. A config
  section for the `reachability:` key, and a mix task that runs the check.
  It runs where the test kit is compiled, in `MIX_ENV=test`.
- `gatehouse_openspec`: the change facts the `planned` and `debt` kinds
  read: open changes, their status and their tasks, in the tree and at the
  base.
- `count-ash-builder-calls-in-the-package-surface`: its call graph
  (`testing/FR-305`) is the graph this change walks; this change adds the
  code-interface and Reactor edges it leaves out.
- Products: nothing runs until a product sets the `reachability:` key and
  adds the step to its prepush.

## Consumers

- RESHER: `tools/gates/ui_reachability.ex` and
  `tools/mix/tasks/resher.ui.reachability.ex` run this gate today, with
  rows in `config/ui_reachability/` and ceilings `ui-debt` and
  `ui-human-exemptions`. It deletes both files, keeps its rows and
  ceilings where they are, and writes its `screens:` and `navigation:`
  functions.
- Axonn and Reelsberry: both declare Ash actions behind LiveView screens
  and have no reachability gate. Each adds the key with its navigation and
  starts with every unreached action as a `debt` row under a ceiling it
  pins.

Cost: one check in `gatehouse` (rows, walk, proofs, ratchet), one collector
and one config section in `lagrange_test_kit`, one change-facts reader in
`gatehouse_openspec`, one mix task, one config key with seven options.
Escape hatch: a product that leaves the key out runs nothing, and one that
needs a fact the collector does not read supplies it through a row of kind
`called_by` or `system`, or keeps its own gate and skips the key.
