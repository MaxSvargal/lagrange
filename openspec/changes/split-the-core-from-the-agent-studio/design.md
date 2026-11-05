## Context

See proposal.md, Why. The cut follows the graph, not a taste: every web_kit
file that names `Lagrange.Engine` is under `lagrange_web/shell/`, and the
two files that name billing and storage are controllers a product mounts
only when it uses those packages. Layers come from ADR 0008 and
`ops/layers.exs`; a package may name layers below it, never above.

The owner's target (2026-11-05) decides where the cut code goes, by
principle XIII's second-consumer rule: code with exactly one consumer and
no planned second becomes a package inside that product's repository, as
a path dependency; it becomes a separately published package, with its
own repository and versions, only when a second product consumes it.
A planned second consumer counts: the owner stated that agents will run
in Reelsberry and RESHER, so the agent engine and what tunes it stay in
Lagrange as optional packages. Lagrange keeps no Russian text: product
language leaves with its code. The owner permitted the move of the
single-consumer parts into Axonn's repository on 2026-11-05.

## Placement

Consumers were counted on 2026-11-05 by `grep` over each product's
tracked `lib`, `apps` and `config` files and over the open drafts, and
planned consumers are the owner's statements of 2026-11-05. "The loop"
is `lagrange_loop` (`run-a-change-through-a-coding-loop`), a Lagrange
package every product repository runs in development.

| Part | Where today | Consumers, planned in brackets | Destination |
|---|---|---|---|
| Chat studio: composer, transcript, rail, plan, wording, run feed, canvas, gate and the rest of `LagrangeWeb.Shell` that names the engine | `lagrange_web_kit/lib/lagrange_web/shell/` | Axonn (up to 55 names); none planned | Axonn's repository |
| Chat studio journeys | `lagrange_test_kit_web` | Axonn | Axonn's repository |
| `studio` messages only moved modules use | `lagrange_web_kit/priv/gettext/` (`studio.pot`, `ru/LC_MESSAGES/studio.po`) | Axonn | Axonn's repository |
| `studio` messages a staying module uses (`shell/layout.ex` reads the domain) | same | every product on the web kit | stays; its `ru` text goes to each product's catalogues |
| `LagrangeWeb.Shell.CapabilityTier` | `lagrange_web_kit/lib/lagrange_web/shell/` | Axonn; Reelsberry (`config/config.exs:54`, telemetry module) | stays in the web kit (two consumers, names no engine module) |
| Shell router, core components, layout, UI, settings pages that name no engine module | same | every product on the web kit | stays |
| Admin kit agent pages: agent profile, prompt, performance, model tier, image model, replay, experiment | `lagrange_admin_kit/lib/lagrange_admin_web/live/` | Axonn (Reelsberry, RESHER) | new optional Lagrange package `lagrange_engine_admin` |
| `atlas_live/` with `AtlasLive.Feed` (the child behind `/agents/live`, `admin-console/FR-027`) | same | Axonn (`axonn_admin/application.ex:20`) (Reelsberry, RESHER) | `lagrange_engine_admin` |
| Engine, all of it: flow runtime, model executor and role sessions, profiles, prompt versions, evals, shipped prompts including `reader.progress`, `reader.size` and `reader.waiting` | `lagrange_engine` | Axonn, Reelsberry (flows, `Deliverables`), the loop (Reuse record of its design) (Reelsberry and RESHER agents; RESHER flows, its change 151) | stays, an optional package |
| Russian examples in `prompt/shipped/reader.progress.md` | `lagrange_engine` | the reader prompt | translation data by `ship-russian-translations-as-a-locale-package` (D6a) |
| `lagrange_hosting` (sandboxes, routing, its senders) | `packages/lagrange_hosting` | Axonn (its `mix.exs:100`) (Reelsberry, not certain) | stays an optional package until its decision point (D7) |
| Framework translations `default`, `errors`, `vocabulary` in `ru` | `lagrange_web_kit/priv/gettext/` | every product | `ship-russian-translations-as-a-locale-package` (another lane) |

A row the move list contradicts is corrected before anything moves: the
list is printed from references, and the table is the reviewed summary
of it. A chat studio module a staying Lagrange package names (other than
in documentation) stays, since that package is its second consumer; the
engine names shell modules only in comments today (`roles/reply.ex:110`,
`roles/model/harness.ex:118`, `roles/model/tool_calls.ex:7`,
`run_event.ex:33`, `client_error.ex:23`), and the move rewrites those
comments.

## Decisions

### D1. Only the chat studio leaves for Axonn's repository

The chat studio is the one part with exactly one consumer and no planned
second; it goes to a package inside Axonn's repository, held as a path
dependency. Alternatives: a `lagrange_studio` package inside the Lagrange
repository (rejected: it was justified by the loop as the studio's second
consumer, and the loop's draft names the engine's flow runtime, role
sessions and model access but no shell module; the claim does not hold);
compile the shell behind `Code.ensure_loaded?(Lagrange.Engine)` guards
inside web_kit (rejected: 15 files and about 20k lines of conditional
compilation, and the api snapshot would still list the studio as
web_kit's surface); a published studio package (rejected until a second
product consumes it).

The package's name and namespace in Axonn are Axonn's; the default the
upgrader step writes is `axonn_studio` with `AxonnStudio.*`. Axonn's
names change once.

### D2. What stays in the web kit

A module stays when a product with AI off uses it, or when a second
consumer names it: `Shell.Router` (`shell_pipelines/1`,
`lagrange_routes/1`, `lagrange_screens/1`), `Shell.CoreComponents`,
`Shell.Layout`, `Shell.UI`, the settings pages that name no engine module,
and `Shell.CapabilityTier`. The script that decides is the reference
graph: a module that names `Lagrange.Engine`, `Lagrange.Billing` or
`Lagrange.Storage`, or is named only by such modules, moves, unless a
second consumer names it. The task prints the list, with each module's
consumers, before it moves anything, and the list is the review
artifact.

### D3. Optional edges for one controller each

`lagrange_billing` and `lagrange_storage` become `optional: true` in the
web kit's `mix.exs`, and each controller module body is wrapped in
`if Code.ensure_loaded?(...)`, the pattern Elixir libraries use for an
optional dependency (Phoenix does it for Jason). The router macro mounts
a route only when its controller is compiled. Alternative: move each
controller into its package (rejected: billing and storage would gain a
Phoenix dependency for one controller).

### D4. One upgrader step

The upgrader's module-rename step (`platform/FR-075`) gets one step
listing every moved name and its new name: the chat studio's names in
Axonn's package and the agent pages' names in `lagrange_engine_admin`.
Keeping `LagrangeWeb.Shell.*` names in Axonn's package was rejected: a
product package defining a framework namespace is the confusion the
namespace gate of `remove-confusing-names` exists to stop.

### D4a. The agent pages and the live feed form an optional package

The agent pages tune the engine, and agents will run in Reelsberry and
RESHER, so they have planned second consumers and stay in Lagrange. They
leave the admin kit, so a product that runs no agents compiles no
engine: `lagrange_engine_admin` depends on `lagrange_admin_kit` and
`lagrange_engine`, names its modules `LagrangeEngineAdmin.*`, registers
its pages through the admin kit's page declaration (`admin-console/FR-059`),
and returns `LagrangeEngineAdmin.AtlasLive.Feed` (`admin-console/FR-027`)
from its extension's children. A product that does not list it gets no
agent page and no feed. Alternative: put the pages into the engine
package (rejected: the engine would gain Phoenix and the admin kit as
dependencies for every product that runs flows without an admin).

### D4b. No studio capability in the framework

An earlier draft of this change added a `studio` capability and
`studio/FR-001`. The chat studio now leaves the framework, so Lagrange
does not specify it; the optional agent pages are specified in the
existing `admin-console` capability (`admin-console/FR-063`). The living
requirements whose code leaves are removed here as REMOVED deltas, and
Axonn's repository takes them into its own specs at the move. Rule for
the list (task 1.3): a requirement leaves when every test that holds it
in `openspec/specs/obligations.lock` moves to Axonn; a requirement held
by a test that stays, stays, and its text is checked for a clause only
the chat studio meets.

### D5. Agent pages register like a product's page

`lagrange_admin_kit` already takes pages from a product through its page
declaration (`codemap.md`, admin_kit row; `admin-console/FR-059`).
`lagrange_engine_admin` registers the agent pages the same way, so the
admin kit needs no agent-specific code.

### D6. The engine stays whole

The engine is an optional Lagrange package: a product compiles it only
when it lists it. After this change no core package (resource, kernel,
web kit, admin kit, test kit web) depends on it. Nothing moves out of it;
`run-a-flow-through-one-deep-interface` reorganizes it in place.

### D6a. Language leaves with its code

Lagrange keeps no Russian text. The chat studio's Russian leaves with
it: the `studio` messages only moved modules use. The engine's
`reader.progress` template carries Russian example sentences; they
become translation data in the engine's `prompt` domain, provided by
each product (`ship-russian-translations-as-a-locale-package`, its
D4 and SCR-001), and the template keeps its English examples. This change does not
edit the template. The framework's own `ru` translations,
and the `studio` messages a staying module uses, are the subject of
`ship-russian-translations-as-a-locale-package`, drafted in another lane;
this change does not touch them. The Russian sender text and
transliteration table in `lagrange_hosting`
(`senders/send_environment_stopped_email.ex`, `routing/label.ex`) and
Russian literals in framework tests are that lane's and the Cyrillic
gate's concern while hosting stays.

### D7. Hosting stays, with a decision point

`lagrange_hosting` has one consumer today (Axonn) and a possible second
(Reelsberry, not certain). It is already optional: no Lagrange package
depends on it, so a product that does not list it compiles none of it.
It stays in Lagrange until a decision point: on 2027-02-05, or when
Reelsberry decides on sandboxes, whichever comes first, a product other
than Axonn either lists it or has an open change that does; if neither,
a change moves it whole into Axonn's repository with its capabilities
`hosting` and `hosting-routing`. Four open drafts edit it in place
(`hand-running-sandboxes-to-a-new-gateway`, `host-clean-by-construction`,
`host-two-products-on-one-machine`, `harden-the-shared-host`), and
staying keeps them valid. The decision point is a row in
`ops/moved.tsv` with status `review 2027-02-05`, so the check of
`platform/FR-143` lists it until it is settled.

Decided 2026-11-05: "develop in Lagrange" (owner, 2026-11-05).
`lagrange_hosting` stays and is developed in Lagrange, and the four
hosting drafts below proceed as written. At the decision point
(2027-02-05 or Reelsberry's sandbox decision, whichever is first) the
question is revisited; if Reelsberry is then the only consumer, the
package moves there whole, into Reelsberry's repository with its
capabilities `hosting` and `hosting-routing`, and the open hosting tasks
of the drafts go with it as the table says.

The four drafts, checked against this decision on 2026-11-05 (amended):

| Change | Status | What it edits in `lagrange_hosting` | Order | At the decision point, if hosting leaves |
|---|---|---|---|---|
| `host-two-products-on-one-machine` | in progress | one after-reload hook in the hosting extension | first; its open tasks are host checks in `lagrange_host` | nothing open in hosting moves |
| `harden-the-shared-host` | in progress | the same after-reload hook (its task 3.1) | after the first, which it builds on | task 3.1 moves if still open |
| `host-clean-by-construction` | draft | `OutageNotice`, `StrandedSandboxes`, `Reconcile`, the unlisted-sandbox rule (its D8) | any time before the decision point; its task 1.3 before this change's task 3.1 (its D7) | its open hosting tasks move; `lagrange_host`, observability and engine tasks stay |
| `hand-running-sandboxes-to-a-new-gateway` | draft | `Extension.adopt_gateway/1` (its task 2.1) | after `keep-the-gateway-and-product-compatible` | task 2.1 moves if still open; the `lagrange_host` alert and `gateway.sh` stay |

So the four are consistent with staying: none moves a hosting module, and
none depends on a module this change moves. The parts each would retarget
are named, so the move change copies the open hosting tasks into Axonn's
tree with their requirement ids instead of rediscovering them. A
`lagrange_host` part never moves: the host tooling serves every product.
`host-clean-by-construction`'s `web-shell/FR-412` is the one requirement
of the four that touches a module this change moves; its D7 lands it
before task 3.1.

## Reuse record

- Mix optional dependencies and `Code.ensure_loaded?/1` for D3.
- `Lagrange.Product.Upgrade` module-rename step (`platform/FR-075`) for D4.
- The admin kit's page declaration and extension children for D4a and D5.
- `openspec/specs/obligations.lock` for the REMOVED list of D4b.
- `Gatehouse.Graph` references and `ops/layers.exs` for the move list and
  for enforcement; no new graph code.
- Boundary 0.10 (already in every package) as the compile-time check that
  web_kit names no moved module.
- Candidates rejected: an umbrella-level `mix xref graph --label runtime`
  report as the enforcement (it shows edges but does not fail on a
  direction); a feature-flag config key (a rule held as data, which the
  conventions refuse).

## Enforcement

- `platform/FR-142` is a fixture product test: it compiles a product that
  lists only web_kit and asserts no engine, billing or storage beam is in
  its build.
- `platform/FR-143` is a check over `ops/moved.tsv`, the move list kept
  after this change archives: a module the list sent to a product,
  defined again under `packages/`, fails it.
- `admin-console/FR-063` is a pair of fixture products, with and without
  `lagrange_engine_admin`, in that package's suite.

## Risks / Trade-offs

- [Axonn churn] about 55 names, its admin mounts and a new package in its
  repository. The upgrader rewrites the names in one step.
- [A module mis-sorted by D2] the list is reviewed before the move, and
  the fixture product of `platform/FR-142` fails if an engine name stays
  behind.
- [Hosting lingers] D7's date and row make the decision due, not open.
- [Compile-connected rows] web_kit's 49 rows over 38 (`pay-down-the-ratchet-rows`)
  mostly point at `Shell.Router`; the move changes them, so that change's
  task 3.2 runs after this one.

## Migration Plan

This change lands after `remove-confusing-names` (the namespace gate
D4 leans on) and `point-every-package-edge-downward` (which settles the
package edges), in that order. Print the move list, write the REMOVED
deltas, make billing and storage optional, create `lagrange_engine_admin`
and move the agent pages into it, then move the chat studio into Axonn's
repository and delete it from Lagrange in paired commits, running the
upgrader on Axonn. Rollback is the revert of both commits; no data
moves.

## Open Questions

None. The package's name in Axonn defaults to `axonn_studio` (D1);
hosting's placement is settled at D7's decision point.
