## Context

See proposal.md, Why. The product gate this change generalises is RESHER's
`tools/gates/ui_reachability.ex` (968 lines) with its wrapper
`tools/mix/tasks/resher.ui.reachability.ex`, designed in RESHER's archived
change 149 (decisions D1 to D12 there). Read on RESHER's tree on
2026-11-19:

- Inputs: compiled beams of the product apps, the Ash domains, the
  Phoenix routers, a navigation function, the release module, the rows in
  `config/ui_reachability/*.txt`, the same rows at the base (`git ls-tree`
  and `git show`), and the names of open changes.
- Rows: 320 in 12 files. `ui-debt` ceiling 1 with 1 debt row;
  `ui-human-exemptions` ceiling 29.
- Findings: `action_unreachable`, `route_unreachable`, `task_undeclared`,
  `navigation_path_unknown`, `row_malformed`, `row_unknown_target`,
  `row_stale`, `row_via_unproven`, `row_unknown_change`, `debt_added`,
  `no_debug_info`.
- The step runs in prepush, not precommit (RESHER D9), because screens
  arrive in later tasks than the actions they call.
- Product-only parts that stay in RESHER: its excluded path prefixes, its
  test namespace, its release module and its navigation areas.

What Lagrange has today:

- `Gatehouse.PackageSurface.Callers` reads debug info into one call graph
  (`testing/FR-305`, `packages/gatehouse/lib/gatehouse/package_surface/callers.ex:39`).
  The approved `count-ash-builder-calls-in-the-package-surface` makes its
  nodes `{module, name, arity}` and counts Ash builder calls that name a
  literal action. Those two things are what this change needs from it,
  and why it is in `depends_on`: without them the walk sees no edge from a
  function to an action. Its Non-Goals leave code interfaces, Reactor and
  any reachability walk to other changes; this is that change.
- `gatehouse` has no runtime Ash or Phoenix dependency. `lagrange_test_kit`
  has Ash and Phoenix, depends on `gatehouse`, and products take it
  `only: :test`. `gatehouse_openspec` reads changes and tasks
  (`Gatehouse.OpenSpec.Tasks`).
- `Gatehouse.Ceilings` keeps a product's ceiling files; only a person's
  `Ceiling-Raise:` commit raises one. `Gatehouse.Base.show/3` reads a file
  at the base.
- The approved `rebuild-the-gates-on-one-check-kernel` plans one ledger and
  a check kernel; a `Gatehouse.Check` keeps working through its shim.
- Lagrange has no screen DSL any more (the archived `remove-the-record-screen`).

The failure this design must answer: on 2026-11-19 a RESHER lane landed
backend actions of an open, approved change whose screens are later tasks
of that change, and the gate rejected 90 new debt rows against a ceiling
of 1 (reported by the orchestrator; RESHER's own log holds the run).

## Goals / Non-Goals

**Goals:**

- One check every product turns on with one config key, keeping RESHER's
  rows, kinds, proofs, ratchet and notes, so RESHER moves without editing
  a row.
- A product supplies only data: screens, navigation, rows, release module.
- An open change's planned screens land with honest rows, and the debt
  ratchet stays as tight as it is for every other row.

**Non-Goals:**

- A finer call graph than module-level links and literal action names
  (proposal, Non-Goals).
- Reading a product's templates for buttons. The screen suite of
  `verification/FR-1237` does that at test time.
- A row ledger of its own inside the check kernel. The rows stay a file
  set the check owns until the kernel's ledger can hold them (D9).

## Decisions

### D1. Three homes: an Ash-free core, a collector in the test kit, change facts in gatehouse_openspec

The check splits at the one place the inputs change shape:

| Part | Package | Reads | Needs |
|---|---|---|---|
| Core: rows, walk, proofs, ratchet, counts, notes | `gatehouse` | a facts map, rows, base rows, ceilings | nothing beyond `gatehouse` |
| Collector: facts from compiled code | `lagrange_test_kit` | domains, resources, interfaces, routers, LiveViews, components, controllers, Reactors, AshOban, AshJsonApi, navigation, screens | Ash, Phoenix (loaded), debug info |
| Change facts | `gatehouse_openspec` | open changes, status, tasks, in the tree and at the base | `Gatehouse.OpenSpec.Tasks`, `Gatehouse.Base` |

The core takes a plain map, so its tests build facts by hand and run in
milliseconds; the collector is tested once against a fixture product. The
optional extensions (AshOban, AshJsonApi, AshPaperTrail) are read only
when `Code.ensure_loaded?/1` finds them.

Alternatives:

- A new package `gatehouse_reachability` with Ash and Phoenix deps. Cleaner
  name, one more package for every product to pin, and the
  package-extraction rule in `docs/agents/conventions.md` prefers an
  existing package of the layer first.
- Optional Ash and Phoenix deps on `gatehouse`. Puts framework knowledge in
  the one package meant to be framework-free, and every gatehouse consumer
  compiles code paths it never runs.
- Everything in `lagrange_test_kit`. The ratchet, rows and notes are pure
  and would then need a database-backed test kit to test.

Recommendation: the split above. Decided 2026-11-19 on approval: the split.

### D2. The facts map is the contract between collector and core

```elixir
%{
  actions: %{{resource, action} => %{type: atom, primary?: boolean, domain: module}},
  interfaces: %{{module, fun, arity} => {resource, action}},
  graph: %{{module, fun, arity} => [{module, fun, arity} | {:action, resource, action}]},
  entries: [{kind, {module, fun, arity}}],     # live, on_mount, component, controller, job
  routes: [%{path: String.t(), live: module | nil, router: module}],
  links: %{module => [String.t()]},           # verified paths a module renders
  navigation: [String.t()],
  screens: [screen],                           # D4
  tasks: [{:mix, String.t()} | {:release, {module, fun, arity}}],
  proofs: %{triggers: ..., json_api: ..., changes: ..., relationships: ..., extensions: ...},
  no_debug_info: [module]
}
```

The core never calls Ash or Phoenix; a fact it lacks is a missing key, and
a missing key fails the check as `facts_incomplete` instead of passing
(`fail-a-gate-in-seconds-on-a-missing-input`). The collector builds
`graph` from `Callers.read/1` of `testing/FR-305` and adds three edge kinds
that change leaves out: a code-interface function to its action, a
Reactor module to each step's `run/3` callees, and a LiveView to the live
components it renders.

### D3. Entry points and the walk

Entry points: LiveView `mount/3`, `handle_params/3`, `handle_event/3`,
`handle_info/2`, `handle_async/3`; `on_mount` hooks named in a router's
`live_session`; live component `update/2`, `handle_event/3`, `render/1`;
public functions of controllers a router routes; the screens' declared
actions (D4); jobs (an AshOban trigger's action, an Oban worker's
`perform/1`). The walk is one breadth-first pass over `graph` from all
entry points at once. Route reachability is a second pass over `links`
from `/`, `navigation` and `public` rows. Both are linear in edges.

Alternative rejected: one walk per action, which repeats the graph for
each of hundreds of actions.

### D4. `screens:` is plain data

```elixir
reachability: [
  screens: {MyAppWeb.Screens, :all, []},
  navigation: {MyAppWeb.Navigation, :paths, []},
  routers: [MyAppWeb.Router],
  release: MyApp.Release,
  rows: "config/ui_reachability",
  skip_paths: ["/api", "/dev"],
  ignore: [MyAppTest]
]
```

Each screen is `%{module: m, routes: [%{path: p, live: lv}], resource: r,
actions: [a | {r2, a}]}`. A product builds this from whatever it has: a
module attribute per LiveView, its ui-intent list, its bulk actions. The
gate checks the data against the router and the resources
(`verification/FR-1356`) so a stale screen entry fails instead of
silently reaching an action.

Alternative rejected: a `use` macro that registers screens at compile
time. It is a screen DSL by another name, which the archived
`remove-the-record-screen` removed.

### D5. Rows, kinds and ceiling names stay RESHER's

Row format, kinds and proofs are RESHER's, with one kind added
(`planned`, D7). The rows directory defaults to `config/ui_reachability`
and the counts keep the names `ui-debt` and `ui-human-exemptions`, held
in the ceiling directory the product's `Gatehouse.Ceilings` setting
names. RESHER therefore moves with no row edit and no ceiling commit.
The names say nothing product-specific.

Per-kind proofs (`verification/FR-1359`): `background` names an AshOban
trigger or an Oban worker reached as a job; `called_by` names a reached
action whose changes, preparations or `after_action` code reach the
target; `dispatch` names the module that dispatches on a value and is
reached; `loaded` names a relationship whose destination read is the
target; `library` names an extension that declares the action;
`api_only` names an AshJsonApi route; `operator` names a reached task. The
`system` kind has no mechanical proof; the reason is for a person, and
each new one is a note (D8).

### D6. The step runs in prepush and the landing run

The check builds the facts from the whole compiled tree, so it does not
narrow to a diff, and precommit runs while screens are still to come.
It runs as a `mix prepush` step and in the landing run, through the mix
task `lagrange_test_kit.reachability`, in `MIX_ENV=test` where the test
kit is compiled. With `planned` rows (D7) a lane can also pass it at
precommit, so a product may add it there; Lagrange does not by default.

Alternative: precommit by default. Catches an island one commit
earlier, costs every commit the full compile walk. Decided 2026-11-19 on
approval: prepush and the landing run.

### D7. An open change's planned screens: a `planned` row bound to an open task

The case: a change splits backend actions and their screens into
separate tasks, the actions land first, and each new action has no screen
yet. The rows must say so honestly, stay visible, end on their own, and
leave no gap for any other debt.

| Option | What it is | Honest | Ratchet for other debt | Ends by itself | Cost |
|---|---|---|---|---|---|
| A. Status quo | only `debt`, `debt_added` refuses new rows | yes | unchanged | n/a | lane blocked until screens exist; agents mislabel rows as `system` |
| B. `planned` kind, `<change>#<task>` | new kind, bound to an open task of an approved change, counted as `ui-planned` | yes | unchanged | yes: ticking the task fails the row | one kind, three findings, change facts |
| C. change-level debt until archive | `debt` naming an open change is not `debt_added` | yes | loosened: any lane can add debt to any open change | only at archive | none new; ratchet weak while big changes stay open |
| D. person raises the ceiling | a `Ceiling-Raise:` commit per landing | yes | unchanged in rule, eroded in practice | no | person in every landing; ceiling noise |
| E. ignore an open change's new actions by diff | no rows at all for actions the diff adds | no: invisible | unchanged | no | none; nothing records the promise |

Recommendation: **B**. It is the only option whose rows are visible, are
bound to the exact task that pays them, and fail on the commit that ticks
that task without paying. Rules (`verification/FR-1361`):

- The change is open with status `approved` or `in-progress` at the base
  and in the tree. A draft cannot plan, so a lane cannot write itself a
  plan to escape the ratchet.
- The task exists in that change's `tasks.md` at the base and is not
  ticked in the tree. A task added in the same diff cannot plan.
- A target that had a row of another kind at the base cannot become
  `planned`, so old debt cannot be relabelled.
- `planned` rows never count toward `ui-debt` or `debt_added`. They count
  as `ui-planned`, printed per change on every run, with no ceiling: the
  open task is their bound.

Residual risk: an approved change can stay open for weeks with planned
rows. Mitigation: the per-change count is printed on every run, and the
change's own tasks cannot be ticked while their rows remain. Decided
2026-11-19 on approval: B.

### D8. Change facts come from gatehouse_openspec

`debt` rows need the open change names; `planned` rows need status and
tasks, at the base and in the tree. The collector asks
`Gatehouse.OpenSpec` for them when it is loaded. Without it, `debt` rows
are checked against directory names under `openspec/changes/` (RESHER's
rule today), and each `planned` row fails as `planned_unsupported`, so a
product without OpenSpec cannot use the kind by accident.

Notes: every row whose target had no row of the same kind at the base is
printed as a note naming file, line and kind, and a green run prints one
line on what the gate does not prove (the proposal's Non-Goals). Notes do
not fail.

### D9. A `Gatehouse.Check` now, a kernel check later

The core lands as a `Gatehouse.Check` with `findings/1`, so it runs
before `rebuild-the-gates-on-one-check-kernel` lands and through that
change's shim after. When the kernel's ledger exists, the rows move into
it as one more ledger kind; this change writes no ledger of its own
beyond the row files the product already keeps.

### D10. Enforcement

The rule is enforced by the check failing the prepush step and the
landing run with the findings named in the spec. The ceilings are
enforced by `Gatehouse.Ceilings` (only a person's `Ceiling-Raise:` commit
raises one). The rows are read from the tree and from the base by
`Gatehouse.Base.show/3`, so a lane cannot compare against a base it
edited.

### Reuse record

| Candidate | What it does | Verdict |
|---|---|---|
| RESHER `tools/gates/ui_reachability.ex` | the whole gate, product-bound | ported: rows, kinds, proofs, ratchet and notes kept; product prefixes, namespaces and navigation become settings; no product word moves |
| `Gatehouse.PackageSurface.Callers` (`testing/FR-305`, widened by `count-ash-builder-calls-in-the-package-surface`) | debug-info call graph with Ash builder edges | adopted as the graph; this change adds code-interface, Reactor and component edges |
| `Gatehouse.Ceilings` | ceiling files, person-only raises | adopted for `ui-debt` and `ui-human-exemptions` |
| `Gatehouse.Base.show/3`, `Base.fork/2` | a file at the base | adopted for base rows and base `tasks.md` |
| `Gatehouse.OpenSpec.Tasks` | parses task lines and ticks | adopted for `planned` |
| `Gatehouse.Bookkeeping` row tails (`# change: owner: until:`) | dated debt rows with owners | considered for `planned`, not adopted: a date guesses when the screen lands, the task tick is the event itself |
| `ops/lib/described_actions.ex` | Ash-introspecting check in ops | pattern reused (domain and action listing), code not: it is Lagrange's own ops check |
| `verification/FR-060` derived live routes | lists a router's live routes at test time | route listing pattern reused; it proves mount and access, not reachability |
| `verification/FR-1237` screen suite (`LagrangeWeb.ScreenActions`) | checks a screen's controls against actions at test time | complementary; a product may build `screens:` from the same declarations |
| `mix xref callers`, `Boundary` | compile-time references | rejected (RESHER D1): neither sees Ash builder calls or code interfaces by action |

## Risks / Trade-offs

- [The collector reads too little of a product (a call through a macro the
  graph does not see)] → the action is unreachable and the product writes a
  `called_by` or `system` row with a reason; the note puts it in front of a
  reviewer.
- [Module-level links over-reach: a page linking to an admin page from a
  hidden branch reaches it] → stated in the green note; the screen suite of
  `verification/FR-1237` checks visibility.
- [`planned` rows linger in a stalled change] → per-change `ui-planned`
  printed every run; the change cannot close its task with rows left.
- [Debug info stripped in some build] → `no_debug_info` fails loudly
  instead of skipping.
- [RESHER's gate and this one disagree during the move] → RESHER runs both
  on one tree before deleting its own (task 6.1) and records the diff.

## Forward review

### Related changes

`mix gatehouse.openspec.related "action reachable screen route navigation
debt rows"` (2026-11-19): `schedule-the-debt-before-its-dates` dates
Bookkeeping debt rows and warns ahead; this change's rows are not
Bookkeeping rows and take no date (Reuse record). `derive-a-products-tests-from-its-declarations`
(`verification/FR-1237`) checks a screen's controls; complementary.
`verification/FR-032` (pressing an action answers through it) and
`verification/FR-060` (derived live routes) test at run time what this
gate reads statically. This change depends on
`count-ash-builder-calls-in-the-package-surface` for the call graph and
runs under `rebuild-the-gates-on-one-check-kernel` through its shim.

### Options

One-way door: the row format, the kind names and the `reachability:`
keys are a public interface products write files against. Criteria, in
order: RESHER moves with no row edit; no other debt loosens; a product
supplies only data; Ash-free core.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Port RESHER's gate, split core / collector / change facts (chosen) | about 1,200 lines over three packages | linear in edges; rows grow per product | three packages to version together | about 1,200 |
| Extend `Callers` with a reachability walk inside `package_surface` | smaller core | `package_surface` grows a second job | mixes surface and reachability findings | about 900 |
| Leave each product its own gate | none | three copies drifting | the 90-row hole fixed three times | 0 here, 3,000 across products |

Switch if: a second product needs a fact the facts map cannot carry
without Ash at the core, or the core grows a Phoenix call.

### Load and time budget

RESHER's D12 sets 3 s as the target for its gate; it was not measured
here. The collector reads every beam once (as `Callers.read/1` already
does for the surface step) and walks once. Task 6.2 measures it on
RESHER's tree and records `MEASURED <date>` in
`docs/agents/measurements.md`; until then no timing is claimed.

### Complexity

O(B + E + R): beams read, call edges walked, rows checked. RESHER today:
320 rows in 12 files; its action, edge and beam counts are measured in
task 6.2.

### Resource bounds

One process, no files written, no ports, no database. Memory holds the
graph of one product's beams. A crash leaves nothing behind; the step
fails.

### Recursion and re-entry

The check reads beams and files and calls no gate, hook or commit. Run
twice on one tree it gives the same findings. The base read uses
`Gatehouse.Base`, which does not check out a tree.

### Failure and degraded mode

A missing setting, a missing fact or a missing ceiling fails the step
with the name of what is missing. Without `gatehouse_openspec`, `debt`
rows fall back to directory names and `planned` rows fail. A product
without the `reachability:` key runs nothing.

### Security and tenancy

n/a: the check reads compiled code and repository files, holds no
secret, and touches no tenant data.

### Public interface

New: the `.gatehouse.exs` key `reachability:` with `screens:`,
`navigation:`, `routers:`, `release:`, `rows:`, `skip_paths:` and
`ignore:`; the mix task `lagrange_test_kit.reachability`; the row format
and kinds; the counts `ui-debt`, `ui-human-exemptions` and `ui-planned`;
the finding codes of the spec. Nothing existing changes.

### Observability

Every run prints the three counts, the planned count per change, and the
notes for new rows. The alarm is the failed step naming the finding.

### Second and third step

Next: Axonn and Reelsberry turn the key on with their debt pinned; the
kernel ledger takes the rows (D9). At 10x products the core stays shared
and only the screens and navigation functions grow.

## Migration Plan

1. Land the core, collector, change facts and mix task with a fixture
   product (tasks 1 to 5).
2. RESHER, in its own change: set `reachability:`, write `screens:` and
   `navigation:`, run both gates on one tree, compare, delete its own gate
   and wrapper. Rollback: remove the key and restore the two files.
3. Axonn and Reelsberry, each in its own change: set the key, write every
   unreached action as `debt` naming that change, pin the ceiling.

## Open Questions

None that change the specs or the tasks; the three open choices above
(D1 package homes, D6 tier, D7 planned rows) are decided by approving
this draft with or without amendment.
