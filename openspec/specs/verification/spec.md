# verification Specification

## Purpose
How the platform checks that its code does what its specs say and that
its tests catch real faults: contracts, examples and injected faults.

## Requirements

### Requirement: `verification/FR-044` — one precommit run reports every failure

`mix precommit` SHALL run every step of the `precommit` gate list, in
order, and SHALL report every failing step in one run. A step SHALL be
skipped only when a step it declares as its prerequisite failed, and the
report SHALL name the skipped step and that prerequisite. The run SHALL
end with a table of every step with its result and wall-clock seconds, and
SHALL exit non-zero when any step failed or was skipped.

#### Scenario: two independent failures in one run {#verification/FR-044/S1}
- **WHEN** a diff breaks both the studio-surface ceiling and the gettext extraction
- **THEN** one `mix precommit` run reports both failures and exits non-zero

#### Scenario: a failed prerequisite skips its dependents {#verification/FR-044/S2}
- **WHEN** `compile --warnings-as-errors` fails
- **THEN** every step that declares compile as a prerequisite is reported as skipped, naming compile

### Requirement: `verification/FR-045` — every gate failure names its fix

Every failure reported by a `precommit` or `openspec.check` step SHALL
carry a fix: a command that, run from the repository root, removes the
failure, or, when no command can, the file and line to edit and what to
put there. A step whose failure carries no fix SHALL fail `mix gates.check`.
`mix fix` SHALL run every fix that is a command and needs no judgment, and
SHALL NOT raise any ceiling or baseline value.

#### Scenario: a ceiling breach names its fix {#verification/FR-045/S1}
- **WHEN** a studio component grows past its ceiling row
- **THEN** the failure names the file, the measured and allowed values, and the fix

#### Scenario: a fixless step fails the gate check {#verification/FR-045/S2}
- **WHEN** a gate step is added whose failure returns no fix
- **THEN** `mix gates.check` fails and names the step

#### Scenario: mix fix never raises a ceiling {#verification/FR-045/S3}
- **WHEN** `mix fix` runs on a tree where one file exceeds its ceiling and gettext is stale
- **THEN** the gettext catalogue is extracted and the ceiling file is unchanged

### Requirement: `verification/FR-046` — the gate table in the docs is the aliases

`docs/agents/gates.md` SHALL hold a generated table of every step of the
`precommit` and `prepush` aliases and of `openspec.check`: its name,
whether it is scoped to the diff, its prerequisite and its fix. `mix
gates.check` SHALL fail when the table differs from what the aliases
produce. The `axonn_web` test prestep SHALL rebuild assets only when an
asset profile it builds is stale.

#### Scenario: an added step without a table row fails {#verification/FR-046/S1}
- **WHEN** a step is added to the `precommit` alias and the docs are not regenerated
- **THEN** `mix gates.check` fails and names the step

#### Scenario: stale admin assets do not rebuild web assets {#verification/FR-046/S2}
- **WHEN** the admin esbuild outputs are missing and the web outputs are current
- **THEN** a one-module `axonn_web` test run builds no assets

### Requirement: `verification/FR-047` — a context's brief is printed from its declarations

`mix gatehouse.brief <Context>` SHALL print, for a context declared in
the contexts file that the `brief:` section of `.gatehouse.exs` names: its
layer, rank and allowed callees; its exports; its Ash domains and each
domain's resources and their action names; every requirement id whose spec
text names one of its modules; a test command that runs the tests under its
paths; and every gate step whose scope covers its paths, with that step's
fix. Every fact SHALL be read from a declaration, a spec or the gate list at
run time; the task SHALL write no file. An unknown context SHALL print the
declared context names and exit non-zero. With `--json` it SHALL print the
same facts as one JSON object.

#### Scenario: a brief lists the context's resources and gates {#verification/FR-047/S1}
- **WHEN** `mix gatehouse.brief Hosting` runs in axonn
- **THEN** it prints the context's layer and rank, each of its resources with its actions, and the gate steps whose scope covers `apps/axonn/lib/axonn/hosting`

#### Scenario: a new resource appears with no doc edit {#verification/FR-047/S2}
- **WHEN** a resource is added to a context's domain and nothing else changes
- **THEN** the next brief for that context lists it

#### Scenario: an unknown context lists the known ones {#verification/FR-047/S3}
- **WHEN** the task is run with a name the contexts file does not declare
- **THEN** it prints the declared names and exits non-zero

#### Scenario: the brief prints as JSON {#verification/FR-047/S4}
- **WHEN** `mix gatehouse.brief Media --json` runs in Reelsberry
- **THEN** it prints one JSON object with the context's layer, exports, domains, requirements, test command and gates

### Requirement: `verification/FR-048` — every documented rule names its check or says it has none

Every paragraph in `CLAUDE.md` and `docs/agents/*.md` that states a rule
SHALL end with `(check: <ref>)`, where `<ref>` is a gate step name or a
tracked test path, or with `(unenforced)`. `mix openspec.check` SHALL fail
on a rule paragraph with neither and on a `<ref>` that resolves to no step
and no file. It SHALL report, without failing, more `(unenforced)` tags
than `docs/agents/unenforced-rules.ceiling` allows.

#### Scenario: an uncited rule fails {#verification/FR-048/S1}
- **WHEN** a paragraph saying a thing must never be done is added to `docs/agents/conventions.md` with no citation or tag
- **THEN** `mix openspec.check` fails and names the file and line

#### Scenario: a dangling citation fails {#verification/FR-048/S2}
- **WHEN** a paragraph cites `(check: lint.nothing)` and no such step or file exists
- **THEN** `mix openspec.check` fails and names the citation

#### Scenario: the unenforced count only falls {#verification/FR-048/S3}
- **WHEN** an `(unenforced)` tag is added and the count exceeds the ceiling
- **THEN** `mix openspec.check` prints a note naming the ceiling file and passes

### Requirement: `verification/FR-055` — a generated skill that lags its usage rules fails the gate

`precommit` SHALL run `mix usage_rules.sync --check` whenever the diff
touches a path that can change a skill `usage_rules.sync` generates: the
root `mix.exs` or `mix.lock`, a `packages/*/usage-rules.md`, a file under
`packages/*/usage-rules/`, a mix task under `packages/*/lib/mix/tasks/`,
or a file under `.claude/skills/`. `prepush` SHALL run it on every push.
The step SHALL fail when the sync would change any file, and its fix
SHALL be `mix usage_rules.sync --yes`, which `mix fix` runs.

#### Scenario: a package rule edited without a resync fails {#verification/FR-055/S1}
- **WHEN** a line is added to `packages/lagrange_resource/usage-rules.md` and the skills are not resynced
- **THEN** `precommit` fails on the `usage_rules` step and names `mix usage_rules.sync --yes` as its fix

#### Scenario: an unrelated diff skips the step {#verification/FR-055/S2}
- **WHEN** the diff touches only `apps/axonn/lib/axonn/webhooks/`
- **THEN** the `usage_rules` step reports itself unaffected and does not run

#### Scenario: a hand edit to a managed skill fails {#verification/FR-055/S3}
- **WHEN** a line inside the managed section of `.claude/skills/lagrange-framework/SKILL.md` is changed by hand
- **THEN** the `usage_rules` step fails

### Requirement: `verification/FR-056` — the agent docs report their rule count and byte size

`docs.rules` SHALL report, without failing, a number of rule blocks
`Gatehouse.DocRules` finds in the docs `.gatehouse.exs` names under
`docs:` (for Axonn, `CLAUDE.md` and `docs/agents/*.md`) that differs from
the number in `docs/agents/rules.count`, naming both numbers. It SHALL
report, without failing, any of those files larger than its row in
`docs/agents/bytes.ceiling` or with no row, naming the file, its size and
its row. `mix docs.rules --write` SHALL lower a row to the file's size.

#### Scenario: a dropped rule is reported {#verification/FR-056/S1}
- **WHEN** a rule paragraph is deleted from `docs/agents/testing.md` and `rules.count` is unchanged
- **THEN** `docs.rules` prints the counted and recorded numbers and passes

#### Scenario: a file over its ceiling is reported {#verification/FR-056/S2}
- **WHEN** `docs/agents/conventions.md` grows past its row in `bytes.ceiling`
- **THEN** `docs.rules` passes and prints the file, its size and its row

#### Scenario: a new file is reported {#verification/FR-056/S3}
- **WHEN** `docs/agents/new-topic.md` is added with no row in `bytes.ceiling`
- **THEN** `docs.rules` passes and prints the file

#### Scenario: write only lowers {#verification/FR-056/S4}
- **WHEN** `mix docs.rules --write` runs with one file shrunk and another grown
- **THEN** the shrunk file's row falls to its size and the grown file's row is unchanged

### Requirement: `verification/FR-057` — Boundary opt-outs past their row are reported

`ops/baselines/boundary_opt_outs.tsv` SHALL hold, per app, the count of
modules declaring `use Boundary` with `check: [in: false` or
`check: [out: false`. `precommit` SHALL print, without failing, an app's
count above its row, naming each opt-out module not present in the last
committed count. `--write` SHALL lower rows. The shell's modules SHALL have
no opt-out.

#### Scenario: a new opt-out is reported {#verification/FR-057/S1}
- **WHEN** a module under `apps/axonn_web/lib` gains `use Boundary, check: [in: false, out: false]`
- **THEN** `precommit` prints the module and the baseline row as a finding and passes

#### Scenario: a removed opt-out lowers the row {#verification/FR-057/S2}
- **WHEN** an opt-out is removed and `--write` runs
- **THEN** the app's row falls by one and no row rises

#### Scenario: the shell has none {#verification/FR-057/S3}
- **WHEN** the baseline check reads `packages/lagrange_web_kit/lib/lagrange_web/shell/`
- **THEN** it finds no opt-out module there

### Requirement: `verification/FR-020` — mutation testing runs only when asked

`mix mutate` SHALL run only when a person or an agent invokes it. No
`precommit`, `prepush`, `verify`, `test.lanes` or `test.affected` step, no
git hook and no CI workflow SHALL invoke it, directly or through a
function it calls. Its results SHALL NOT fail any gate.

#### Scenario: no gate runs the task {#verification/FR-020/S1}
- **WHEN** the repository's gate aliases, the functions they call, its git hooks and its CI workflows are read
- **THEN** a `mutate` alias exists and none of them invokes `mix mutate`

### Requirement: `verification/FR-041` — a file under the cap needs no row

The design gate of a project with a design system (Axonn's `mix design.lint`)
SHALL read a per-file ceiling. That ceiling SHALL declare an absolute cap for each measured field.
A file whose every measure is at or under the cap SHALL pass with no row
and SHALL NOT have one. A file over a cap SHALL have a row; a measure over
its row SHALL be reported (`testing/FR-059`) and SHALL NOT fail the gate.
`--write` SHALL lower every row to the measured value and SHALL delete every
row the cap makes needless.

#### Scenario: a small file passes without a row {#verification/FR-041/S1}
- **WHEN** a new studio component under every cap is added with no ceiling row
- **THEN** the design gate passes

#### Scenario: a needless row is deleted by --write {#verification/FR-041/S2}
- **WHEN** a ceiling row exists for a file under every cap and the design gate runs with `--write`
- **THEN** the row is gone and no other row's value rose

#### Scenario: a large file over its row fails {#verification/FR-041/S3}
- **WHEN** a file over the line cap grows past its row
- **THEN** the design gate prints the file, the row and the measured value as a finding and does not fail on it

### Requirement: `verification/FR-043` — a baseline reports growth

The domain-graph check SHALL print the `--write` command when any count is
under its baseline, SHALL print each count over its baseline or edge not in
it as a reported finding without failing, and SHALL fail on an edge a rule
forbids. It SHALL run as a precommit step scoped to `apps/*/lib` and
`packages/*/lib`.

#### Scenario: a removed dependency passes {#verification/FR-043/S1}
- **WHEN** a diff removes the only reference from one context to another
- **THEN** the domain-graph check passes and prints the command that lowers the baseline

#### Scenario: a new dependency is reported {#verification/FR-043/S2}
- **WHEN** a diff adds a reference between two contexts that the baseline does not list
- **THEN** the domain-graph check names the edge as a reported finding and passes

### Requirement: `verification/FR-049` — a gettext catalogue changes only when a message does

The web app's gettext extraction SHALL write file references without line
numbers and SHALL sort messages by msgid. Moving code within a file that
holds a translated string SHALL NOT change any catalogue. The repository
SHALL NOT hold a catalogue for the source locale (`en`); `en` SHALL remain
a locale a user can choose, and a string in it SHALL render as its msgid.

#### Scenario: moving a line changes no catalogue {#verification/FR-049/S1}
- **WHEN** a `gettext` call is moved ten lines down within its file and `mix gettext.extract --merge` runs
- **THEN** no file under `priv/gettext` changes

#### Scenario: two new msgids extract independently {#verification/FR-049/S2}
- **WHEN** two branches each add one different msgid and each runs the extraction
- **THEN** `git merge-file` over their `default.pot` produces no conflict

#### Scenario: the source locale renders its msgid {#verification/FR-049/S3}
- **WHEN** a user whose locale is `en` loads a page
- **THEN** every translated string renders as its msgid and no catalogue under `priv/gettext/en` exists

### Requirement: `verification/FR-050` — a ceiling or baseline merges by row key

Every `*.ceiling` file, every `ops/baselines/*.tsv` and
`openspec/specs/obligations.lock` SHALL be merged by the `bookkeeping`
merge driver (`ops/scripts/bookkeeping_merge.exs`) as a map from row key to
value. A row changed on
one side only SHALL take that side's value; a row added on one side SHALL
be kept; a row removed on one side and unchanged on the other SHALL be
removed. A row changed on both sides SHALL take the value the file's rule
prescribes:

- for a count (every row of a `:scalar` ceiling, and every row of a `test.ceiling` except `wall`): each numeric field as ours + theirs − base, where base is 0 when the base lacks the row, floored at 0;
- for any other ceiling numeric field: the lower value;
- for a baseline or a lock row: a conflict.

A lock row's key SHALL be its requirement or scenario id. Comment lines
changed on both sides SHALL keep both
sides' lines. The merged file SHALL keep the current branch's row order,
sorted by key when both sides are, and SHALL contain no conflict marker
unless a row could not be settled, in which
case that row alone SHALL carry the standard markers and the driver SHALL
exit non-zero.

#### Scenario: two raises of different rows merge cleanly {#verification/FR-050/S1}
- **WHEN** one side raises the row for file A and the other the row for file B in `studio-surface.ceiling`
- **THEN** the merge succeeds and the result holds both raised rows

#### Scenario: both sides change one ceiling row {#verification/FR-050/S2}
- **WHEN** both sides change the same `studio-surface.ceiling` row to different values
- **THEN** the merge succeeds with the lower value of each field

#### Scenario: both sides change one baseline row {#verification/FR-050/S3}
- **WHEN** both sides change the same `compile_connected.tsv` row to different values
- **THEN** the driver exits non-zero and only that row carries conflict markers

#### Scenario: both sides change one count {#verification/FR-050/S4}
- **WHEN** `test.ceiling` has `hand_written 583` at the base, ours lowers it to `582` and theirs raises it to `584`
- **THEN** the merge succeeds with `hand_written 583`, and a `wall` row changed on both sides takes the lower value

#### Scenario: neighbouring lock rows merge cleanly {#verification/FR-050/S5}
- **WHEN** one side adds `billing/FR-010` with its scenario rows and the other changes the digest of `billing/FR-011` in `obligations.lock`
- **THEN** the merge succeeds holding both, and a digest changed on both sides conflicts alone naming `mix gatehouse.openspec.lock --write`

### Requirement: `verification/FR-051` — every clone merges bookkeeping the same way

`.gitattributes` SHALL assign the `bookkeeping` merge driver to every file
`verification/FR-050` names, and `mix setup` SHALL register the driver in
the clone's git config. A file matching those patterns without the
attribute SHALL fail `mix openspec.check`.

#### Scenario: setup registers the driver {#verification/FR-051/S1}
- **WHEN** `mix setup` runs in a fresh worktree
- **THEN** `git config merge.bookkeeping.driver` names `ops/scripts/bookkeeping_merge.exs`

#### Scenario: an unattributed ceiling fails the check {#verification/FR-051/S2}
- **WHEN** a new `*.ceiling` file is added under a path `.gitattributes` does not cover
- **THEN** `mix openspec.check` fails and names the file and the `.gitattributes` line to add

### Requirement: `verification/FR-005` — a violated contract in production is recorded and changes nothing

In production, by default, an `ensures`, `invariant`, action `requires` or
step `requires` that does not hold SHALL NOT change the result, the error
or the next step of the work that broke it. It SHALL emit one telemetry
event and record one violation, which names the subject, the check, the
tenant when there is one, and the run when there is one. Operators SHALL
be able to read the violation, and tenants SHALL NOT. Inside a run, the
violation SHALL also be a wall on that run. A product SHALL be able to set
the production mode to `:refuse`, for all contracts or per contract: a
violated contract then rolls back the action's transaction and returns a
field-free error naming the check, a precondition's error blames the
caller and a postcondition's or invariant's blames the action, and the
violation is still recorded. In dev and test every contract SHALL assert,
whatever the production mode.

#### Scenario: an action breaks its ensures in production {#verification/FR-005/S1}
- **WHEN** an action whose result breaks its `ensures` runs with verification recording
- **THEN** the caller receives the action's own result, unchanged; one violation event carries the subject and the check; and a violation is recorded for that subject

#### Scenario: a flow step breaks its invariant in production {#verification/FR-005/S2}
- **WHEN** a flow step's result breaks the step's `invariant` while verification is recording
- **THEN** the run goes on to its next step and completes, and the run carries a wall of kind `verification` naming the step

#### Scenario: a product chooses refusal {#verification/FR-005/S3}
- **GIVEN** production mode `:refuse` for `withdraw`'s `ensures`
- **WHEN** a `withdraw` whose result breaks it runs
- **THEN** the caller receives an error naming the check and blaming the action, no row is written, and one violation is recorded

#### Scenario: dev asserts whatever production says {#verification/FR-005/S4}
- **GIVEN** production mode `:record` and the dev environment
- **WHEN** an action breaks its `ensures`
- **THEN** the call raises naming the subject and the check

### Requirement: `verification/FR-034` — journeys are one form for pages and products

`use LagrangeWeb.Journey` SHALL declare journeys:
- each journey's state SHALL be built from `given` and `actor`, as in the
  examples kit;
- its steps SHALL be a person's acts (`visit`, `fill`, `press`,
  `answer`), run through `Phoenix.LiveViewTest`;
- each `expect` SHALL be asserted after the step before it.

A failure SHALL name the journey and the step's ordinal. This includes a
`press` of an action the page does not show. Each journey SHALL be keyed
`journey:<module>/<name>`.

A journey marked `smoke: true` SHALL be tagged `:playwright` and run in
a browser. No other journey SHALL be. The number of smoke journeys
SHALL NOT exceed the integer in `apps/axonn_web/smoke.ceiling`.

An `actor` SHALL sign the journey in through the sign-in option the
product passes once (`testing/FR-036`), and every `visit` after it, through
LiveView's test client or in a browser, SHALL carry that signed-in session.
A journey with no `actor` SHALL visit signed out. `press` SHALL take, as
well as a gate action's name, a CSS selector or a button's text on any
page, and SHALL submit the form that holds the control with the values
`fill` gave. `expect shows:` and `hides:` SHALL take text as well as a
selector.

#### Scenario: a journey answers a gate through the page {#verification/FR-034/S1}
- **WHEN** a journey parks an AskPipeline run, visits it, expects the approve action and the copies field, presses approve, and expects the gate decided and gone
- **THEN** the journey passes, keyed under `journey:`, and is not tagged `:playwright`

#### Scenario: a failure names the journey and the step {#verification/FR-034/S2}
- **WHEN** one journey presses an action the page does not show, and another expects a decision that was not made
- **THEN** the first fails naming the journey, `publish_now` and step 3, and the second fails naming the journey and step 4

#### Scenario: smoke journeys stay under the ceiling {#verification/FR-034/S3}
- **WHEN** the smoke journeys are listed, and a journey without `smoke: true` is compiled
- **THEN** there is at least one, there are no more than the ceiling, each is tagged `:playwright`, and the other is not

#### Scenario: an actor's visits are signed in {#verification/FR-034/S4}
- **GIVEN** a product screen that only a signed-in member may open, and a journey without `smoke: true` that says `actor :member` and then visits it twice
- **WHEN** the journey runs
- **THEN** both visits mount the screen for the member, and the same journey without `actor` fails naming its first visit and the redirect to sign-in

#### Scenario: a product's own button is pressed {#verification/FR-034/S5}
- **GIVEN** a product screen listing the member's current session and one other, the other with a button labelled `End session` that is not a gate action
- **WHEN** a journey signed in as the screen's member presses `text: "End session"` and expects `shows: [text: "1 session"]`
- **THEN** the journey passes

#### Scenario: missing text names the step {#verification/FR-034/S6}
- **GIVEN** the same screen
- **WHEN** one journey presses `text: "Sign out everywhere"`, which the screen does not draw, and another expects `shows: [text: "No sessions"]` after its first step
- **THEN** the first fails naming the journey, the text and step 2, and the second fails naming the journey, the text and step 2

### Requirement: `verification/FR-060` — a router's live routes are derived

For every live route of a router, the test kit SHALL run three examples:
- signed out: the route redirects to sign-in, unless its `live_session` is
  public;
- signed in with a role the `live_session` admits: the route mounts;
- signed in, with a path parameter naming another tenant's record: the
  route answers not found.

A signed-in example SHALL pass only when the route answers 200 or
redirects to a path the `use` lists as admitted; any other redirect SHALL
fail naming the route and where it went. The `use` SHALL take `only:` and
`except:`, each a list of paths or `live_session` names, and
`__lagrange_underivable__/0` SHALL list each route they leave out with
that reason. A route with a path parameter SHALL get its signed-in and
other-tenant examples when the `use` names, for that parameter, a function
that makes a record in a given tenant; without one the route SHALL be
listed as underivable. The kit SHALL sign each signed-in example in through
the sign-in option the product passes once (`testing/FR-036`), and the
product's case SHALL need no tag handling for it. A `use` that derives no
example SHALL fail to compile, naming the router and the filters.

#### Scenario: a signed-out visit is redirected {#verification/FR-060/S1}
- **WHEN** the derived routes suite visits a non-public live route signed out
- **THEN** it is redirected to sign-in

#### Scenario: another tenant's record is not found {#verification/FR-060/S2}
- **GIVEN** a route with an `:id` parameter
- **WHEN** a signed-in member visits it with another tenant's record id
- **THEN** the route answers not found, and no data of that record is rendered

#### Scenario: a redirect nobody listed fails {#verification/FR-060/S3}
- **GIVEN** a router whose guarded routes redirect every signed-in member to `/account/password`, and a `use` that lists no admitted redirect
- **WHEN** the derived routes suite runs
- **THEN** every signed-in example fails, naming its route and `/account/password`

#### Scenario: routes are filtered {#verification/FR-060/S4}
- **GIVEN** a `use` with `except: [:test_only]` over a router whose `test_only` live session holds two routes
- **WHEN** the suite is compiled
- **THEN** no example is derived for those two routes, and `__lagrange_underivable__/0` lists each with the reason that `except:` left it out

#### Scenario: a path parameter with a record maker {#verification/FR-060/S5}
- **GIVEN** a guarded route `/notes/:id` and a `use` that names a record maker for `:id`
- **WHEN** the derived routes suite runs
- **THEN** the signed-in example visits a record of the signed-in tenant and the route mounts, and the other-tenant example visits a record of another tenant and the route answers not found

#### Scenario: no sign-in glue in the product's case {#verification/FR-060/S6}
- **GIVEN** a product whose conn case handles no `signed_in:` tag, and whose sign-in option names a function that signs a conn in for a role
- **WHEN** the derived routes suite runs
- **THEN** every signed-in example is signed in through that function and mounts

### Requirement: `verification/FR-061` — a smoke journey is a declaration

Each smoke flow `apps/axonn_web/smoke.ceiling` counts SHALL be a journey
declaration run with `smoke: true`, using only the journey kit's verbs. No
smoke file SHALL import the browser driver or define its own browser
helpers. A verb a flow needs that the kit lacks SHALL be added to the kit,
not written in the file.

#### Scenario: a smoke file holds journeys {#verification/FR-061/S1}
- **WHEN** the smoke files are read
- **THEN** each defines its flows with `journey`, and none imports the browser driver or defines a function

#### Scenario: the same journey runs both ways {#verification/FR-061/S2}
- **GIVEN** a smoke journey
- **WHEN** it runs without the browser tier and with it
- **THEN** it passes both times, under LiveViewTest and in the browser

### Requirement: `verification/FR-064` — the gate tools are a framework package any project configures

The generic gate tools SHALL live in the framework package `packages/gatehouse`.
That package SHALL depend on nothing beyond Elixir, Mix and ExUnit, and no
file under its `lib` SHALL name an `Axonn`, `AxonnWeb` or `Ops` module or an
`apps/`, `packages/` or `ops/` path. It SHALL read a project's settings from
`.gatehouse.exs` at the project root, and only in `Gatehouse.Config`. A
project's gate steps SHALL come from the module that file names under
`gates:`, which implements the `Gatehouse.Gate` behaviour. A check that
reports findings SHALL implement `Gatehouse.Check`, and the diff planner
SHALL implement `Gatehouse.Planner`. Every public module of the package
SHALL carry a `@moduledoc`, and its `mix.exs` SHALL list the files a hex
package ships.

#### Scenario: the package names no product {#verification/FR-064/S1}
- **WHEN** every file under `packages/gatehouse/lib` and `packages/gatehouse/mix.exs` is read
- **THEN** none names `Axonn`, `AxonnWeb`, `Ops.`, `apps/`, `packages/` or `ops/`
- **AND** `mix.exs` declares no dependency other than `ex_doc` for `:dev`

#### Scenario: Axonn's gates plug in through the config file {#verification/FR-064/S2}
- **WHEN** the root `.gatehouse.exs` is read and the module it names under `gates:` is loaded
- **THEN** that module is `Ops.Gates` and declares `@behaviour Gatehouse.Gate`
- **AND** its `steps(:precommit)` returns `Gatehouse.Step` structs with the same names, in the same order, as the table in `docs/agents/gates.md`

#### Scenario: every public module is documented {#verification/FR-064/S3}
- **WHEN** each module compiled from `packages/gatehouse/lib` is inspected
- **THEN** each has a `@moduledoc` that is not `false`, or is a Mix task with a `@shortdoc`

### Requirement: `verification/FR-065` — no tool is loaded by path

No file under `apps/`, `packages/` or `ops/lib`, and no root
`mix.exs` or `.gatehouse.exs`, SHALL call `Code.require_file` on a file
under `ops/lib`. Root `mix.exs` and every umbrella app that uses `Ops.*`
SHALL take `ops/` as the path dependency `:axonn_ops` with
`only: [:dev, :test], runtime: false`. `ops/mix.exs` SHALL take `gatehouse`
the same way. The `precommit`, `prepush` and `fix` aliases SHALL run
`gatehouse.run precommit`, `gatehouse.run prepush` and `gatehouse.fix`.

#### Scenario: nothing path-loads ops code {#verification/FR-065/S1}
- **WHEN** every tracked `.ex` and `.exs` file under `apps/`, `packages/` and `ops/lib`, and root `mix.exs`, is read
- **THEN** none calls `Code.require_file` with a path containing `ops/lib`

#### Scenario: ops is a dev and test dependency {#verification/FR-065/S2}
- **WHEN** root `mix.exs`, `apps/axonn/mix.exs` and `ops/mix.exs` are read
- **THEN** the first two declare `{:axonn_ops, path: ..., only: [:dev, :test], runtime: false}`
- **AND** `ops/mix.exs` declares `{:gatehouse, path: ..., only: [:dev, :test], runtime: false}`

#### Scenario: the gate aliases call the package {#verification/FR-065/S3}
- **WHEN** root `mix.exs` is read
- **THEN** `precommit` runs `gatehouse.run precommit`, `prepush` runs `gatehouse.run prepush` and `fix` runs `gatehouse.fix`

### Requirement: `verification/FR-066` — a generated app has precommit and prepush from the package

`LagrangeGen.dependencies/0` SHALL include
`{:gatehouse, path: "vendor/gatehouse", only: [:dev, :test], runtime: false}`,
and the build's release SHALL vendor `gatehouse` beside the other framework
packages. A generated app SHALL get a `.gatehouse.exs` and the aliases
`precommit: "gatehouse.run precommit"` and
`prepush: "gatehouse.run prepush"`. Its precommit SHALL run, in order:
compile with warnings as errors, unused-dependency check, format check,
the test-hygiene check, the restated-dependencies check
(`platform/FR-105`) and quarantine. Its prepush SHALL run the same steps
over the whole tree, then the affected tests. In a generated app the
test-hygiene step SHALL print its findings and SHALL NOT fail the gate
(`testing/FR-054`: a generated app gets advice, never a refusal).

#### Scenario: the scaffold depends on the package {#verification/FR-066/S1}
- **WHEN** `LagrangeGen.dependencies/0` is called and the release's package list is read
- **THEN** the list holds the `gatehouse` entry with `only: [:dev, :test], runtime: false`
- **AND** the release vendors `gatehouse`

#### Scenario: a generated app's gates are the default set {#verification/FR-066/S2}
- **WHEN** `priv/base/.gatehouse.exs` and `priv/base/mix.exs.eex` in `packages/lagrange_gen` are read
- **THEN** the config names the steps `compile`, `deps.unlock`, `format`, `test_hygiene`, `restated deps` and `quarantine`, in that order, for precommit, and adds `test.affected` for prepush
- **AND** `mix.exs.eex` holds the `precommit` and `prepush` aliases

#### Scenario: a hygiene finding in a generated app is advice {#verification/FR-066/S3}
- **WHEN** the generated app's `test_hygiene` step runs over a test that calls `Process.sleep/1`
- **THEN** the step prints the file, line and replacement, and its result is `:ok`

### Requirement: `verification/FR-067` — the layer and context-graph engine is `Gatehouse.Graph`

The layer map, context ranks and exports, module-reference measurement,
edge baseline and migration parser SHALL live in `packages/gatehouse` as
`Gatehouse.Graph`, which SHALL name no `Ash`, `Spark` or `Foundry` module.
`Gatehouse.Graph.violations/2` SHALL be public and pure: given edges and a
graph config, it SHALL return `Gatehouse.Finding` structs without reading
files. Edge sources beyond the AST SHALL plug in through
`Gatehouse.Graph.Source`, listed under `graph:` in `.gatehouse.exs`.
`graph: [root:]` SHALL measure a product's tree, one context per
directory, and `mix gatehouse.graph --check` SHALL fail when product code
names a framework module that no resolved dependency's `api.snapshot`
lists. Lagrange's ops suite SHALL measure its own packages through
`Gatehouse.Graph.measure/2`.

#### Scenario: the engine names no framework {#verification/FR-067/S1}
- **WHEN** every file under `packages/gatehouse/lib/gatehouse/graph` and `packages/gatehouse/lib/gatehouse/graph.ex` is read
- **THEN** none names `Ash`, `Spark` or `Foundry`

#### Scenario: a rank violation is found from given edges {#verification/FR-067/S2}
- **WHEN** `Gatehouse.Graph.violations/2` is called with one edge from context `Shop.Orders` (rank 1) to `Shop.Basket` (rank 2) of one layer, and one edge back
- **THEN** one finding names the edge `Shop.Orders -> Shop.Basket` and none names `Shop.Basket -> Shop.Orders`

#### Scenario: Axonn configures the engine {#verification/FR-067/S3}
- **WHEN** Axonn's `.gatehouse.exs` is read
- **THEN** `graph:` names a `root:`, a `namespace:` and a `contexts:` file, and `mix gatehouse.graph --check` fails on a framework module no `api.snapshot` lists

### Requirement: `verification/FR-068` — the OpenSpec process checks are the `gatehouse_openspec` package's, configured by paths

The scenario-to-test links, grader `source_of` references, `promoted-to:`
pointers, archived-scenario promotion, change shape, change status and
requirement-id checks, and the mutation recorder that writes into a
change's `tasks.md`, SHALL live in the standalone library package
`packages/gatehouse_openspec` under `Gatehouse.OpenSpec`. That package SHALL
depend on `gatehouse` and nothing else beyond `ex_doc` for `:dev`, SHALL
name no `Axonn`, `AxonnWeb` or `Ops` module and no `apps/`, `packages/` or
`ops/` path, and SHALL read its paths from `openspec:` in `.gatehouse.exs`,
a key it claims through `Gatehouse.Config.Section`. Axonn's
`openspec.check` SHALL run these checks through
`Ops.Gates.steps(:openspec_check)`, and `ops/lib` and
`apps/axonn/dev/mix_tasks` SHALL hold no copy of them. The ceiling and
baseline merge driver SHALL stay in `gatehouse`.

#### Scenario: the package names no product {#verification/FR-068/S1}
- **WHEN** every file under `packages/gatehouse_openspec/lib` and `packages/gatehouse_openspec/mix.exs` is read
- **THEN** none names `Axonn`, `AxonnWeb`, `Ops.`, `apps/`, `packages/` or `ops/`
- **AND** `mix.exs` declares `gatehouse` and no dependency other than `ex_doc` for `:dev`

#### Scenario: Axonn configures the package and keeps no copy {#verification/FR-068/S2}
- **WHEN** the root `.gatehouse.exs` is read and `ops/lib` and `apps/axonn/dev/mix_tasks` are listed
- **THEN** `extensions:` names `Gatehouse.OpenSpec` and `openspec:` names `ops/baselines/unlinked_scenarios.baseline`
- **AND** none of `ops/lib/{scenario_links,grader_refs,promoted_pointers}.ex`, `ops/lib/mutation/record.ex`, `apps/axonn/dev/mix_tasks/openspec.ids.check.ex`, `openspec.status.check.ex` or `openspec_check/{tree,archived_scenarios,scenario_links}.ex` exists

#### Scenario: an unlinked scenario is found in a fixture project {#verification/FR-068/S3}
- **WHEN** `Gatehouse.OpenSpec.ScenarioLinks.findings/1` runs over a project whose `.gatehouse.exs` names its trees and an empty baseline, with one spec scenario `{#shop/FR-001/S1}` no test keys and one `{#shop/FR-001/S2}` a test tags
- **THEN** one finding names `shop/FR-001/S1` and none names `shop/FR-001/S2`

### Requirement: `verification/FR-069` — a prepush rerun skips only what the change cannot affect

`mix prepush` SHALL record each step that passed together with the hash of
the working tree it ran on. That tree holds tracked and untracked files and
leaves ignored ones out. A rerun SHALL report a recorded step as passed
earlier only when one of these holds:

- the current tree's hash equals the recorded one;
- the step has a diff scope, and every path that differs between the
  recorded tree and the current one is a path that scope would skip.

Every other recorded step SHALL run again. A step with no diff scope SHALL
run again on any difference. `compile` SHALL never be recorded. A ledger
line that carries no tree hash SHALL be ignored, so the step runs.

#### Scenario: a merge after a partial run reruns the steps it touches {#verification/FR-069/S1}
- **WHEN** prepush recorded `format` and `source_rules` as passed, then a merge of `main` changes an `.ex` file, and prepush runs again
- **THEN** `format` and `source_rules` run again and neither is reported as passed earlier

#### Scenario: fixing the failed step keeps unrelated steps skipped {#verification/FR-069/S2}
- **WHEN** prepush recorded `gettext` as passed and failed `lint.comments`, and the only edit before the rerun is a comment in one `.ex` file outside every gettext source
- **THEN** `gettext` is reported as passed earlier and `lint.comments` runs

#### Scenario: an unchanged tree skips every recorded step {#verification/FR-069/S3}
- **WHEN** prepush runs twice with no change to the working tree between the runs
- **THEN** every step recorded by the first run is reported as passed earlier on the second

#### Scenario: a name-only ledger skips nothing {#verification/FR-069/S4}
- **WHEN** `_build/prepush.passed` holds step names written before this requirement, with no tree hash
- **THEN** prepush runs every step

### Requirement: `verification/FR-071` — every capability spec's size is reported against its byte ceiling

The spec check SHALL report a finding when an
`openspec/specs/<cap>/spec.md` is larger than its row in
`openspec/specs/bytes.ceiling`, or has no row, naming the file, its size
and its ceiling, and SHALL NOT fail for it (`testing/FR-059`). Its
`--write` SHALL lower a row to the file's size and SHALL never raise one.

#### Scenario: a spec over its ceiling fails {#verification/FR-071/S1}
- **WHEN** `openspec/specs/billing/spec.md` grows past its row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, its size and its ceiling, and passes

#### Scenario: a new capability needs a row {#verification/FR-071/S2}
- **WHEN** a capability spec is added with no row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, and passes

#### Scenario: write only lowers {#verification/FR-071/S3}
- **WHEN** `--write` runs with one spec shrunk and another grown
- **THEN** the shrunk spec's row falls to its size and the grown spec's row is unchanged

### Requirement: `verification/FR-079` — a report proposes demotions from eight weeks of catches

A report SHALL read the ledger over the last eight weeks and list, per
step, its catches (runs where it failed), runs, total seconds, and a
proposed home. A step with no catch in the window SHALL be proposed for
demotion one tier (precommit to prepush, prepush to nightly) or deletion
from nightly, unless it declares that it guards isolation or security. A
step with fewer than eight weeks of rows SHALL be proposed to stay. The
report SHALL also give, over the same window, the share of non-merge commits
that touched only specs, docs or ceilings and baselines, and the share that
touched a package's `lib`. The report SHALL change no gate list.

#### Scenario: a silent step is proposed for demotion {#verification/FR-079/S1}
- **GIVEN** a ledger in which a precommit step ran 400 times over eight weeks and never failed
- **WHEN** the report runs
- **THEN** it proposes moving that step to prepush, with its runs and seconds, and the gate lists are unchanged

#### Scenario: a silent isolation step stays {#verification/FR-079/S2}
- **GIVEN** a step that declares it guards isolation and never failed in eight weeks
- **WHEN** the report runs
- **THEN** it proposes the step stay, naming the exemption

#### Scenario: the report gives the process share {#verification/FR-079/S3}
- **GIVEN** eight weeks of history with 100 non-merge commits, 26 touching only `openspec/`, `docs/` or ceilings and baselines, and 33 touching `packages/*/lib`
- **WHEN** the report runs
- **THEN** it prints 26% process-only and 33% library

### Requirement: `verification/FR-084` — the gate tooling's tests live with the tooling
Every test that exercises a gate-tooling module SHALL live under the tooling's own test directory, not under a product application's test tree.

#### Scenario: a product test tree names no gate-tooling module {#verification/FR-084/S1}
- **WHEN** the test files under `apps/` are searched for gate-tooling module names
- **THEN** none is found, and the moved tests pass from `ops/test`

### Requirement: `verification/FR-100` — the gettext step sees every msgid the app and the web kit call
The precommit `gettext` step SHALL fail when the web app's catalogue lacks a msgid that `apps/axonn_web` or `packages/lagrange_web_kit` calls, and `mix gettext.extract` in `apps/axonn_web` SHALL write that msgid back with a reference relative to the umbrella root for a kit file.

#### Scenario: a missing msgid fails the step {#verification/FR-100/S1}
- **WHEN** one msgid called from the app and one called from the kit are deleted from `default.pot` and the precommit `gettext` step runs
- **THEN** the step fails naming `priv/gettext/default.pot`

#### Scenario: extraction restores the catalogue {#verification/FR-100/S2}
- **WHEN** `mix gettext.extract` then runs in `apps/axonn_web` in dev
- **THEN** `default.pot` is byte for byte what it was before the deletion

### Requirement: `verification/FR-901` — a source scan lists files through git

`Gatehouse.SourceRules.files/2` and `Gatehouse.Registries.Source.files/2`
SHALL list a glob with `**` through `git ls-files` under the glob's literal
prefix, so no walk enters an ignored tree or follows a symlink; outside a git
work tree they SHALL list through `find`, which follows no symlink.

#### Scenario: a looping link does not stall the scan {#verification/FR-901/S1}
- **WHEN** a root holds `packages/x/tmp/loop` linking back to the root and a rule globs `packages/**/*.ex`
- **THEN** both functions return the tracked files in under a second and none under `tmp/`

### Requirement: `verification/FR-902` — the source cache keeps one file per scan

When the source cache saves a scan, it SHALL remove the files of the same
scan name made under another module hash, and drop rows whose file is gone.

#### Scenario: a rule module edit leaves one file per rule {#verification/FR-902/S1}
- **WHEN** a scan is saved under one module hash and then under another
- **THEN** the cache directory holds one file for that scan

### Requirement: `verification/FR-903` — gate and rule code walks no tree from the root

A source rule SHALL fail on each disk walk in gate or rule code (the
`gatehouse*` packages and `ops/lib`): a `Path.wildcard` or
`Gatehouse.RawFile.wildcard`, called or piped, whose pattern holds `**`
anywhere or holds no string literal; a `:filelib.wildcard` or
`:filelib.fold_files`; and a function that lists a directory with `File.ls`,
`File.ls!` or `:file.list_dir` and calls itself. A walk SHALL pass when the
`no_root_walk` seam lists its file with a reason, or when the `root_walks`
baseline under `ops/baselines/` holds its file with a count at least the
file's walks. Each finding SHALL name the file, the line, and the fix: match
the glob against `Gatehouse.SourceRules.listed/3`, or list the file in the
seam with its reason. A baseline row above its file's count, a row whose
file holds no walk, and a row the base's copy of the baseline lacks while
the base holds that copy SHALL each fail, naming the row.

#### Scenario: a root-wide wildcard is named {#verification/FR-903/S1}
- **WHEN** rule code calls `Path.wildcard(Path.join(root, "**/*.ex"))`
- **THEN** the rule names that file and line

#### Scenario: a deep or data-driven wildcard is named with its fix {#verification/FR-903/S2}
- **GIVEN** rule code that calls `Path.wildcard(Path.join(root, "_build/*/lib/*/priv/**/*"))` on one line and `root |> Path.join(ref) |> Path.wildcard()` on another
- **WHEN** the rule runs
- **THEN** it names both lines, and each message names `Gatehouse.SourceRules.listed/3` and the `no_root_walk` seam

#### Scenario: a bounded literal and a flat listing pass {#verification/FR-903/S3}
- **GIVEN** rule code that calls `Path.wildcard(Path.join(root, "packages/*/mix.exs"))` and, in a function that does not call itself, `File.ls!(dir)`
- **WHEN** the rule runs
- **THEN** it names neither

#### Scenario: a recursive listing is named {#verification/FR-903/S4}
- **GIVEN** rule code holding `defp walk(dir)` that calls `File.ls!(dir)` and `walk/1` on each entry, and a call to `:filelib.fold_files/5`
- **WHEN** the rule runs
- **THEN** it names the line of `defp walk` and the line of the `:filelib` call

#### Scenario: the baseline holds today's walks and only shrinks {#verification/FR-903/S5}
- **GIVEN** a file with two walks, a base whose baseline holds that file at `2`, and the lane's baseline in four variants: the row at `2`, at `1`, at `3`, and at `2` with a second row for a file the base's baseline lacks
- **WHEN** the rule runs over each variant
- **THEN** the first passes, the second names the file's walk lines, the third names the row as above its count, and the fourth names the new row

### Requirement: `verification/FR-904` — a runaway rule or step fails by name

Every source rule and gate step SHALL run in a process with a heap cap
(`max_heap_size`, kill). A rule or step killed by it SHALL fail naming
itself and the cap, and the rest of the run SHALL go on.

#### Scenario: a rule over its heap cap is named {#verification/FR-904/S1}
- **WHEN** a rule builds a term past its cap
- **THEN** the source rules report a finding naming the rule and the cap, and the other rules' findings stand

### Requirement: `verification/FR-905` — precommit holds each step's memory to a baseline

The gate summary SHALL show each step's peak memory beside its time. A gate
SHALL fail when a step's peak passes its baseline by more than double plus
100 MB, naming the step, the peak and the baseline.
`mix gatehouse.memory --write` SHALL record the last run's peaks as the
baseline, keeping the rows of steps it did not run.

#### Scenario: a step past its baseline fails {#verification/FR-905/S1}
- **WHEN** a step's baseline is 50 MB and it peaks at 400 MB
- **THEN** the gate fails naming the step, its peak and its baseline

#### Scenario: --write keeps the rows it did not measure {#verification/FR-905/S2}
- **WHEN** the last run measured one step and the baseline holds two
- **THEN** `--write` updates the measured row and keeps the other

### Requirement: `verification/FR-081` — the gate tools install into a Mix project the platform did not generate

The gate package SHALL provide an installer that, run in any Mix project,
writes a gate config with the default steps, the `precommit` and
`prepush` aliases, the bookkeeping merge driver and a `.gitattributes`
line for every bookkeeping file it writes. After installing, the
project's precommit SHALL pass on its unchanged tree and SHALL fail on a
planted defect, naming the file and the fix. The OpenSpec checks SHALL be
added by their own installer only when the project has an OpenSpec tree.

#### Scenario: a fresh Phoenix project gets working gates {#verification/FR-081/S1}
- **GIVEN** a new Phoenix project with no gate config
- **WHEN** the installer runs and then precommit runs
- **THEN** precommit passes, and every bookkeeping glob in the config has a merge line

#### Scenario: a planted defect fails with its fix {#verification/FR-081/S2}
- **GIVEN** the installed project with an unformatted file
- **WHEN** precommit runs
- **THEN** it fails naming the file and the command that fixes it

### Requirement: `verification/FR-082` — every gate step runs alone with a stable exit contract

Each configured step SHALL be runnable on its own by name. It SHALL exit
zero when it passes or only reports, and non-zero when it blocks. With
the JSON format it SHALL print each finding with file, line, message, fix
and whether it blocks. The package SHALL ship a runner config for
ex_check, lefthook and pre-commit that calls the steps this way.

#### Scenario: a reported finding exits zero {#verification/FR-082/S1}
- **WHEN** a non-blocking step with a finding runs alone with the JSON format
- **THEN** it exits zero and prints the finding with `blocks: false`

#### Scenario: a blocking finding exits non-zero {#verification/FR-082/S2}
- **WHEN** a blocking step with a finding runs alone
- **THEN** it exits non-zero and prints the finding with its fix

#### Scenario: a shipped runner config runs the steps {#verification/FR-082/S3}
- **GIVEN** the installed project with the shipped lefthook config
- **WHEN** lefthook runs its pre-commit hook over a blocking defect
- **THEN** the hook fails with the step's message and fix

### Requirement: `verification/FR-911` — `mix gatehouse.fix` exits non-zero when a fix fails

`mix gatehouse.fix` SHALL run every step's `{:run, command}` fix, and SHALL exit non-zero naming
each command that exited non-zero.

#### Scenario: one fix of two fails {#verification/FR-911/S1}
- **WHEN** two steps failed and the first's fix command exits non-zero
- **THEN** the second's fix still ran, and `mix gatehouse.fix` raises naming the first command

#### Scenario: every fix succeeds {#verification/FR-911/S2}
- **WHEN** each failed step's fix command exits 0
- **THEN** `mix gatehouse.fix` returns normally

### Requirement: `verification/FR-990` — a product's generated skills that lag their usage rules fail its gate

Gatehouse SHALL offer a `:usage_rules` step a project names in `gates:`. It SHALL run `mix
usage_rules.sync --check` from the project root in the `dev` environment, whatever environment
the gate and its shell run in, and fail when the sync would change a file. Its fix SHALL be `mix
usage_rules.sync --yes`. In `precommit` it SHALL run when the diff touches `mix.exs`, `mix.lock`
at the root or a file under `.claude/skills/`. It SHALL NOT be a Gatehouse default, since it needs
the `usage_rules` dependency. `mix lagrange_gen.install`'s default `.gatehouse.exs` SHALL name it
in both gates.

#### Scenario: skills in step with their rules pass {#verification/FR-990/S1}
- **WHEN** the sync would change nothing
- **THEN** the step passes

#### Scenario: a changed page fails and names the fix {#verification/FR-990/S2}
- **WHEN** a managed page differs from what the sync would write
- **THEN** the step fails with the sync's output and its fix is `mix usage_rules.sync --yes`

#### Scenario: a diff that cannot change a skill skips the step {#verification/FR-990/S3}
- **WHEN** the diff touches only a file under `lib/`
- **THEN** the step reports itself unaffected and does not run

#### Scenario: the check runs in dev under any shell {#verification/FR-990/S4}
- **WHEN** the shell exports `MIX_ENV=test` and a `MIX_BUILD_PATH`
- **THEN** the check runs in `dev`, under `_build/dev`

#### Scenario: an installed product's default gates name the step {#verification/FR-990/S5}
- **WHEN** `mix lagrange_gen.install` writes `.gatehouse.exs`
- **THEN** its `precommit` and `prepush` gates both name `:usage_rules`

### Requirement: `verification/FR-1011` — the roadmap is derived from change metadata

A draft SHALL be planned when it holds `design.md`, `tasks.md` and a
contract (or the proposed contract `verification/FR-1024` names), or when
its metadata sets `skip_specs: true` and it holds `tasks.md`, and its
metadata does not read `plan: ready`. A maintenance draft SHALL be a
planned draft with `skip_specs: true`, `origin: agent` and
`blast_radius: contained` that holds a proposal and tasks and no `specs/`
folder or contract.

`mix gatehouse.openspec.roadmap` SHALL print, from the metadata of every
change on the tree read through the product's dialect: waves, where wave 0
holds open changes whose dependencies are all met (`verification/FR-1293`)
and wave n holds open changes whose latest unmet dependency is in wave
n-1; each change's state (draft to plan; planned draft waiting for
approval; approved and startable; approved and waiting, naming each unmet
dependency; archived); its radius, `stream:`, `exclusive:`, `milestone:`
and `origin:`. For each milestone in `openspec: [milestones:]` (a name and
what a person sees when it is reached), it SHALL print the open changes it
waits on: those marked with it and every open change they depend on.
`--json` SHALL print the same as JSON, and `--markdown` as a table. The
task SHALL write no file.

#### Scenario: three changes in order {#verification/FR-1011/S1}
- **GIVEN** archived A, approved B depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** B is in wave 0 and startable, C is in wave 1 and a draft, A is archived, and no file changed

#### Scenario: a block list of dependencies {#verification/FR-1011/S2}
- **GIVEN** a change whose `depends_on:` is a block list over two lines
- **WHEN** the task runs with `--json`
- **THEN** the output names both dependencies and the same waves as with the same list written on one line

#### Scenario: a milestone {#verification/FR-1011/S3}
- **GIVEN** `milestones: [m1: "a company with its warehouses"]`, open change B marked `milestone: m1`, and open change A that B depends on
- **WHEN** the task runs
- **THEN** m1 is printed with its text, waiting on A and B; once both are archived it is printed as reached

#### Scenario: a maintenance draft {#verification/FR-1011/S4}
- **GIVEN** a draft with `skip_specs: true`, `origin: agent`, a proposal and tasks
- **WHEN** the task runs
- **THEN** the draft is planned and waiting for approval, marked as maintenance

#### Scenario: a met dependency that is not archived {#verification/FR-1011/S5}
- **GIVEN** approved A with every task ticked and not archived, approved B with an open task depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** A and B are in wave 0, B is startable, and C is in wave 1 and a draft

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain, and a diff that changes an existing test file while
no implementation file changes: no file under a `lib/` directory, none under the repository's `.githooks/` directory, and none under a `priv/` directory outside its `test*` and `fixtures` entries. For any other actor it SHALL report the same
findings and end the step `warned`. During a merge of the base, the diff
SHALL start from the base's side (`verification/FR-1003`): a test file
equal to it is no change, and every hunk that differs from it SHALL count.

#### Scenario: assertions removed {#verification/FR-1002/S1}
- **WHEN** an agent's diff removes three `assert` lines from a test file and adds one
- **THEN** the step blocks and its finding names the file and both counts

#### Scenario: a test rewritten alone {#verification/FR-1002/S2}
- **WHEN** an agent's diff changes an existing test file and no file under `lib/`
- **THEN** the step blocks and its finding names the test file

#### Scenario: a person's diff {#verification/FR-1002/S3}
- **WHEN** the same diff is committed with `GATEHOUSE_ACTOR` unset
- **THEN** the step reports the finding and ends `warned`

#### Scenario: a priv file changes with its test {#verification/FR-1002/S4}
- **WHEN** an agent's diff changes an existing test file and a file under `priv/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: no implementation file changes {#verification/FR-1002/S5}
- **WHEN** an agent's diff changes an existing test file and only documents and `priv/` test or fixture files
- **THEN** the step blocks and its finding names the test file

#### Scenario: a hook file changes with its test {#verification/FR-1002/S6}
- **WHEN** an agent's diff changes an existing test file and a file under `.githooks/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: the base's own rewrite in a merge {#verification/FR-1002/S7}
- **GIVEN** a work branch with a `lib/` commit, and `main` with a commit that removes three assertion lines from a test file and adds one
- **WHEN** the agent merges `main` into the work without committing and the step runs
- **THEN** the step finds nothing

#### Scenario: an assertion the merge drops {#verification/FR-1002/S8}
- **GIVEN** the merge of S7 in progress
- **WHEN** the agent also removes one assertion line that `main`'s side keeps
- **THEN** the step blocks and its finding names the file, one line removed and none added

### Requirement: `verification/FR-1003` — an agent does not edit read-only paths

The `:readonly` step SHALL refuse, for an agent actor, a diff that adds,
changes or deletes a file matching a `readonly:` glob, and SHALL report it for
any other actor. `mix gatehouse.install` SHALL put `.gatehouse.exs` in
`readonly:`.

`GATEHOUSE_ACTOR` SHALL name the actor for every check that asks who is
committing: `agent` for an agent session's diff, `runner` for the loop's
own commits, and unset, or any other value, for a person. Other drafts
read these values from here.

The base ref this step and `verification/FR-1002` and `FR-1004` compare
against SHALL be `mix gatehouse.run --base REF` when given, else the
`base:` setting, else `main`. When the base ref has an upstream (`REF@{upstream}`), the diff SHALL start from the nearer of where HEAD left the ref and where HEAD left the upstream, the one that descends from the other, so commits on either that HEAD already holds are not the work's, whether the local ref is behind its upstream or diverged from it. When HEAD holds both and neither descends from the other, the diff SHALL start from a merge of the two, so the commits of both are not the work's; a merge that conflicts SHALL leave the diff starting where HEAD left the ref. During a merge, HEAD SHALL count `MERGE_HEAD` as its parent, so the merged base's commits are not the work's before the merge commit either. When the current branch is the base branch,
or HEAD is detached at the base commit, the read-only, task-ledger and
test-integrity steps SHALL end `skipped` and say why. A named branch at
the base commit SHALL be checked. The pre-commit hook SHALL refuse a commit whose current branch is the base branch, except a merge commit made by `mix lagrange.land` and a commit by the person actor, and SHALL name a lane or intake branch as the place for the commit.

#### Scenario: the gate config {#verification/FR-1003/S1}
- **WHEN** an agent's diff changes `.gatehouse.exs`
- **THEN** the step blocks and names the path and the glob it matched

#### Scenario: no setting {#verification/FR-1003/S2}
- **WHEN** `readonly:` is absent and the install has not run
- **THEN** the step finds nothing

#### Scenario: a configured base branch {#verification/FR-1003/S3}
- **GIVEN** `base: "develop"`, and a branch cut from `develop` that is behind `main`
- **WHEN** an agent's diff on that branch changes a `readonly:` file that `develop` and `main` hold differently
- **THEN** the step compares against `develop`, blocks, and names `develop` as the base

#### Scenario: the base branch itself {#verification/FR-1003/S5}
- **GIVEN** `base: "develop"` and the current branch `develop`
- **WHEN** an agent stages a change to a `readonly:` file and the gate runs
- **THEN** the read-only, task-ledger and test-integrity steps end `skipped`, each saying the branch is the base

#### Scenario: a base behind its upstream {#verification/FR-1003/S6}
- **GIVEN** a local `main` behind its upstream, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits the upstream gained after `main`

#### Scenario: a base diverged from its upstream {#verification/FR-1003/S7}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`, or against `origin/main` with `--base`
- **THEN** the check sees only that file

#### Scenario: a branch that merged both sides of a diverged base {#verification/FR-1003/S8}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch that merged both
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits of either side

#### Scenario: a commit on the local base branch is refused {#verification/FR-1003/S9}
- **GIVEN** a checkout on `main`, the base branch, and a staged draft change or an approval
- **WHEN** an agent or orchestrator actor commits
- **THEN** the pre-commit hook refuses, names `main` as the base branch and names a lane or intake branch as the place for the commit

#### Scenario: a land merge and a person's commit pass {#verification/FR-1003/S10}
- **GIVEN** a checkout on `main`
- **WHEN** `mix lagrange.land` makes its merge commit, or the person actor commits
- **THEN** the hook lets both through

### Requirement: `verification/FR-1004` — a change's task list keeps its tasks

The `Gatehouse.OpenSpec.TaskLedger` check SHALL refuse, for an agent actor,
a change whose `tasks.md` lost a task or changed a task's text since the
base ref, and a task ticked in the diff without each line
`tick_requires:` names.

#### Scenario: a task deleted {#verification/FR-1004/S1}
- **WHEN** an agent's diff removes task 2.3 from a change's `tasks.md`
- **THEN** the check blocks and names the change and the task

#### Scenario: a tick without its evidence {#verification/FR-1004/S2}
- **WHEN** `tick_requires:` names `Caught-by:` and an agent's diff ticks a task with no such line
- **THEN** the check blocks and names the task and the missing line

### Requirement: `verification/FR-1005` — a gate run names its base and prints its results

`mix gatehouse.run GATE --base REF` SHALL run GATE with REF as the base
ref of `verification/FR-1003`. `--json` SHALL print one JSON line per step
result, as each lands, holding the step's name, its status, its findings
(file, line, message) and the step's fix.

#### Scenario: a named base {#verification/FR-1005/S1}
- **GIVEN** `base: "develop"`
- **WHEN** `mix gatehouse.run precommit --base release` runs
- **THEN** the read-only step compares against `release`

#### Scenario: results as JSON {#verification/FR-1005/S2}
- **WHEN** `mix gatehouse.run precommit --json` runs and `format` fails
- **THEN** one JSON line names `format` with status `failed`, each finding's file, line and message, and the step's fix

### Requirement: `verification/FR-1081` - a relative link in an agent-read doc resolves to a file

With `docs: [links:]` in `.gatehouse.exs`, every relative markdown link
(`[text](target)`, `![alt](target)` and a reference definition
`[ref]: target`) in a file the globs match SHALL name a path the
repository lists, as a tracked or untracked but not ignored file, or a
directory holding one. The target is read relative to the doc's own
directory, without its `#anchor` and `?query`, and percent-decoded. A
finding names the doc, the line and the target. The check SHALL skip a
target with a scheme (`http:`, `https:`, `mailto:`), a link inside a
fenced code block or an inline code span, and a link in an HTML comment.
A glob that matches no file is a finding of the dead-path check.

#### Scenario: a link to a missing file fails {#verification/FR-1081/S1}
- **GIVEN** a fixture repository whose `docs/agents/a.md` links `../METHODOLOGY.md`, which no listing holds, and `b.md` in the same directory, which exists
- **WHEN** the `doc_links` check reads the repository
- **THEN** it reports one finding, `docs/agents/a.md` at the line of the first link, naming `../METHODOLOGY.md`, and none for `b.md`

#### Scenario: text that is not a relative link is skipped {#verification/FR-1081/S2}
- **GIVEN** a doc with an `https:` link, a `mailto:` link, a link inside a fenced block, a link inside an inline code span and a link inside an HTML comment, each to a path that does not exist
- **WHEN** the check reads it
- **THEN** it reports nothing

#### Scenario: a directory resolves and an ignored file does not {#verification/FR-1081/S3}
- **GIVEN** a doc linking `../../packages/x` (a directory holding a tracked file) and `../../_build/log.md` (a file the repository ignores)
- **WHEN** the check reads it
- **THEN** it reports the ignored file and not the directory

### Requirement: `verification/FR-1082` - an anchor names a heading of its target

A link with an `#anchor` to a markdown file, or `#anchor` alone for the
doc itself, SHALL name a heading of that file, by the slug GitHub gives
it: lower-cased, punctuation other than hyphens and underscores dropped,
spaces turned into hyphens, a repeated slug suffixed `-1`, `-2`, in the
order of the headings. Headings inside a fenced code block do not count.
An anchor into a file that is not markdown is not read.

#### Scenario: an anchor with no heading fails {#verification/FR-1082/S1}
- **GIVEN** `skills.md` linking `methodology.md#when-it-is-stuck`, and `methodology.md` existing with no heading of that slug
- **WHEN** the check reads the repository
- **THEN** it reports the link with the anchor named, and the same link passes once the heading `## When it is stuck` exists

#### Scenario: slugs follow the rules of the host {#verification/FR-1082/S2}
- **GIVEN** a target with the headings `## A, B: c_d`, `## Same`, `## Same` and, inside a fenced block, `## Hidden`
- **WHEN** links to `#a-b-c_d`, `#same`, `#same-1`, `#same-2` and `#hidden` are read
- **THEN** only `#same-2` and `#hidden` are reported

#### Scenario: an in-page anchor and a non-markdown target {#verification/FR-1082/S3}
- **GIVEN** a doc linking `#missing` and `#present` (a heading of its own) and `lib/a.ex#L10`, which exists
- **WHEN** the check reads it
- **THEN** it reports `#missing` only

### Requirement: `verification/FR-1083` - the gate reads the changed docs, and every doc when a target may be gone

The `doc_links` step SHALL fail its gate on any finding of FR-1081 or
FR-1082. In `precommit` it SHALL read the changed docs the globs match,
and every doc when a changed path no longer exists; with no such path it
SHALL skip. In `prepush`, in `--all` runs and in `openspec.check` it SHALL
read every doc. Its fix names the finding's file and line.

#### Scenario: only a changed doc is read {#verification/FR-1083/S1}
- **GIVEN** a diff that changes one doc under `docs/agents/` and no deleted path, while another unchanged doc holds a broken link
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on the changed doc alone and does not report the other doc

#### Scenario: a deleted target runs the step whole {#verification/FR-1083/S2}
- **GIVEN** a diff that deletes `packages/x/usage-rules.md`, which an unchanged doc links
- **WHEN** `Ops.DiffScope` plans the step
- **THEN** it runs on every doc and reports the unchanged doc's link

#### Scenario: a clean tree passes whole {#verification/FR-1083/S3}
- **GIVEN** this repository at the commit that lands the change
- **WHEN** `mix gatehouse.step doc_links --all` runs
- **THEN** it exits 0 with no finding, and `mix prepush` lists the step

### Requirement: `verification/FR-1050` - the commit hook grades the repository the commit names

The plugin's `PreToolUse` hook on `Bash` SHALL find, for each `git`
invocation in the command whose subcommand is `commit`, the directory
that invocation commits in: its `-C` options applied in order, each
relative to the one before, as git applies them, starting from the
directory the last `cd DIR` earlier in the command moved to, else from
the tool input's `cwd`. A `-C` or `cd` path naming `$NAME` or `${NAME}`
SHALL be expanded from an assignment `NAME=value` (or `export
NAME=value`) earlier in the command, else from `HOME`. A commit whose
directory still holds `$`, `$(` or a backquote after that SHALL be
refused, the refusal naming the unexpanded path and `git -C <absolute
path> commit` as the form to use. It SHALL grade each other directory's
nearest checkout holding a `.gatehouse.exs`, and SHALL pass a commit whose
directory has none, whatever the session's `cwd` holds. A command naming
no `git commit` SHALL pass without grading.

#### Scenario: a commit into another checkout {#verification/FR-1050/S1}
- **GIVEN** a session whose `cwd` is a directory with no `.gatehouse.exs`, and a gated fixture checkout W whose gate fails
- **WHEN** the hook receives `git -C W commit -m x`
- **THEN** it blocks with W's gate report

#### Scenario: the session's checkout is not graded for another's commit {#verification/FR-1050/S2}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and an ungated directory U
- **WHEN** the hook receives `git -C U commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: chained -C options {#verification/FR-1050/S3}
- **GIVEN** a gated fixture checkout at `R/w` whose gate fails
- **WHEN** the hook receives `git -C R -C w commit -m x`
- **THEN** it blocks with the gate report of `R/w`

#### Scenario: a cd earlier in the command moves the commit {#verification/FR-1050/S4}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and a gated checkout K whose gate passes
- **WHEN** the hook receives `cd K && git commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: a variable assigned in the command is expanded {#verification/FR-1050/S5}
- **GIVEN** the checkouts of S4
- **WHEN** the hook receives `W=K; git -C "$W" commit -m x`, and then `git -C "${W}" commit -m x` with `W=K` exported earlier in the same command
- **THEN** both pass, and A's gate did not run

#### Scenario: a path the hook cannot expand is refused {#verification/FR-1050/S6}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate passes
- **WHEN** the hook receives `git -C "$UNSET_DIR" commit -m x`, and then `git -C "$(pwd)" commit -m x`
- **THEN** it blocks both, each refusal naming the unexpanded path and `git -C <absolute path> commit`, and A's gate did not run

### Requirement: `verification/FR-1051` - the post-edit test runs with its checkout's deps

The plugin's `SessionStart` hook SHALL record in its stamp, beside the
lock's hash and `MIX_ENV`, the `MIX_DEPS_PATH` and `MIX_BUILD_PATH` the
preparation ran with, or that none was set. The `PostToolUse` test hook
SHALL run `mix test` for an edited test file with the paths its
checkout's stamp records, and with its own environment unchanged when
the checkout holds no stamp.

#### Scenario: a recorded deps path {#verification/FR-1051/S1}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory, and a `mix` stub that records its environment
- **WHEN** an edit to a test file of that checkout runs the hook from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: no stamp {#verification/FR-1051/S2}
- **GIVEN** an unprepared checkout and the stub of S1
- **WHEN** the hook runs with `MIX_DEPS_PATH=/tmp/d` in its environment
- **THEN** the stub ran with `MIX_DEPS_PATH=/tmp/d`

### Requirement: `verification/FR-1052` - no hook guards paths by command text

The plugin SHALL ship no hook that refuses a tool call because a path
or a word appears in a command's text; the `readonly` step over the
diff (`verification/FR-1003`) is the path guard. `mix
gatehouse.hooks.check` SHALL run each `PreToolUse` hook whose matcher
matches `Bash` in the project's and the user's Claude settings and in
the enabled plugins, with a fixed corpus of read-only commands that name
each `readonly:` path and each word of a write verb inside a longer
word, each with a 10 s bound, and SHALL fail naming each hook and input
the hook refuses. `docs/agents/conventions.md` SHALL state the
workarounds for a third-party hook the check names.

#### Scenario: the plugin's own hooks pass the corpus {#verification/FR-1052/S1}
- **GIVEN** a fixture project whose only hooks are the plugin's, and a `readonly:` glob `openspec/specs/**`
- **WHEN** `mix gatehouse.hooks.check` runs
- **THEN** it passes and names the corpus inputs it ran

#### Scenario: a hook that reads command text {#verification/FR-1052/S2}
- **GIVEN** the fixture of S1 plus a project hook that refuses any command containing `openspec/specs`
- **WHEN** the check runs
- **THEN** it fails naming that hook and the input `cat openspec/specs/verification/spec.md`

### Requirement: `verification/FR-1073` - a change says whether it can be archived

`mix gatehouse.openspec.archive_ready <change>` SHALL exit 0 only when:
every task of the change is ticked; `openspec validate --strict` passes
for it; each MODIFIED or REMOVED requirement title exists in the living
spec; no ADDED title exists there already; no SCR under the change is
undecided; `Gatehouse.OpenSpec.TaskLedger` finds no ticked task without
its required notes; and archiving the change in a throwaway copy of the
tree with `mix gatehouse.openspec.archive` leaves no scenario-link or
obligation-lock finding the current tree does not have. Otherwise it
SHALL exit 1 and print each reason. A MODIFIED title that an unarchived
change ADDs SHALL be reported naming that change as the one to archive
first. With `--verify` it SHALL also run the task `archive_ready:
[verify:]` names and fail on its non-zero exit; with no such setting
`--verify` SHALL fail saying so. It SHALL leave the working tree as it
found it.

#### Scenario: a ready change {#verification/FR-1073/S1}
- **WHEN** a fixture change has every task ticked with its notes, validates, and modifies a title the living spec holds
- **THEN** the task exits 0

#### Scenario: a title that is not there yet {#verification/FR-1073/S2}
- **GIVEN** change `b` modifies a requirement that unarchived change `a` adds
- **WHEN** the task runs for `b`
- **THEN** it exits 1 naming the title and `a` as the change to archive first

#### Scenario: verify with no grader set {#verification/FR-1073/S3}
- **WHEN** `--verify` runs with no `archive_ready: [verify:]` setting
- **THEN** it exits 1 saying no grader is set

#### Scenario: a scenario named only in a test title {#verification/FR-1073/S4}
- **GIVEN** a fully ticked fixture change that adds a scenario whose test names it in the test title and carries no `@tag scenario:`
- **WHEN** the task runs for it
- **THEN** it exits 1 with a reason naming the scenario as having no test keyed by it after the archive, and the working tree is unchanged

#### Scenario: the tree is already red {#verification/FR-1073/S5}
- **GIVEN** a living scenario with no test keyed by it, and a fully ticked fixture change whose own scenarios are all keyed
- **WHEN** the task runs for the change
- **THEN** it exits 0

### Requirement: `verification/FR-1162` - a subagent's Bash commands run as the agent actor

The plugin's `PreToolUse` hook for `Bash` SHALL, when its input holds a non-empty `agent_id`, print a `hookSpecificOutput` whose `updatedInput` is the input's `tool_input` with `command` prefixed by `export GATEHOUSE_ACTOR=agent; `, and SHALL set no `permissionDecision`. When the input holds no `agent_id` it SHALL print nothing, so the main session's commands are unchanged.

#### Scenario: a subagent's command runs as the agent {#verification/FR-1162/S1}
- **GIVEN** an input with `agent_id` and the command `printenv GATEHOUSE_ACTOR`
- **WHEN** the hook runs and `bash` runs the output's `updatedInput.command` with `GATEHOUSE_ACTOR` unset
- **THEN** it prints `agent`

#### Scenario: the main session is untouched {#verification/FR-1162/S2}
- **GIVEN** an input with no `agent_id`
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0

#### Scenario: other input fields and the decision are kept {#verification/FR-1162/S3}
- **GIVEN** an input with `agent_id` and a `tool_input` holding `command` and `description`
- **WHEN** the hook runs
- **THEN** `updatedInput.description` equals the original and the output holds no `permissionDecision`

### Requirement: `verification/FR-1163` - the actor hook never fails a command

The hook SHALL exit 0 and print nothing when its input is not valid JSON, when `command` is not a string, or when the command already starts with `export GATEHOUSE_ACTOR=agent; `.

#### Scenario: malformed input passes through {#verification/FR-1163/S1}
- **WHEN** the hook receives `not json` and an input whose `command` is a number
- **THEN** it prints nothing and exits 0

#### Scenario: a prefixed command is not prefixed twice {#verification/FR-1163/S2}
- **GIVEN** an input with `agent_id` whose command starts with `export GATEHOUSE_ACTOR=agent; `
- **WHEN** the hook runs
- **THEN** it prints nothing and exits 0

### Requirement: `verification/FR-1161` - an edited Elixir file is formatted

The plugin's `PostToolUse` hook for `Edit`, `Write` and `MultiEdit` SHALL run `mix format` on an edited `.ex`, `.exs`, `.heex` or `.leex` file that lies under a directory holding `.gatehouse.exs`, from that directory, with the deps and build paths its checkout's stamp records (`verification/FR-1051`). It SHALL run nothing for any other file, SHALL compile and test nothing, and SHALL exit 0 whether or not the format succeeds, reporting a failure on stderr.

#### Scenario: an Elixir file is formatted {#verification/FR-1161/S1}
- **GIVEN** a gated checkout and a `mix` stub that records its arguments and working directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout
- **THEN** the stub ran `format` with that file from the checkout root, and the hook exited 0

#### Scenario: another file type is skipped {#verification/FR-1161/S2}
- **GIVEN** the checkout and stub of S1
- **WHEN** the hook receives an edit to a `.md` file of that checkout
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: a file outside a gated root is skipped {#verification/FR-1161/S3}
- **GIVEN** an `.ex` file under no directory holding `.gatehouse.exs`
- **WHEN** the hook receives an edit to it
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: the stamp's deps path is used {#verification/FR-1161/S4}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: a format failure does not block {#verification/FR-1161/S5}
- **GIVEN** a stub whose `format` exits 1 with a message
- **WHEN** the hook receives an edit to an `.ex` file of the checkout
- **THEN** the hook exited 0 and the message is on stderr

### Requirement: `verification/FR-1053` - the text step and the commit-msg hook share one Cyrillic class

`Gatehouse.Text` SHALL hold the one list of Cyrillic code point ranges:
the blocks Cyrillic, Cyrillic Supplement, Cyrillic Extended-A, B and C
(U+0400-U+052F, U+2DE0-U+2DFF, U+A640-U+A69F, U+1C80-U+1C8F). The `text`
step's matcher (`verification/FR-1040`) SHALL be built from that list.
The commit-msg helper `packages/gatehouse/priv/githooks/commit-msg-text`
(`verification/FR-1041`) SHALL match the same ranges by their UTF-8
bytes, through one byte pattern that `Gatehouse.Text` generates from the
list and that the helper holds between two marker lines. A test SHALL
fail when the helper's pattern differs from the generated one, and SHALL
give the step's matcher and the helper every code point of each range
and the code point on either side of it, failing on any verdict on
which the two differ.

#### Scenario: every Cyrillic block is refused in a message {#verification/FR-1053/S1}
- **GIVEN** `text: [cyrillic: :forbid]`
- **WHEN** four commit messages each hold, on body line 3, one letter from U+0500-U+052F, U+1C80-U+1C8F, U+2DE0-U+2DFF or U+A640-U+A69F, written in the test as `\u{...}` escapes
- **THEN** the helper refuses each one naming line 3, as the `text` step names a file holding the same letter

#### Scenario: the step and the hook agree on every code point {#verification/FR-1053/S2}
- **GIVEN** each range of `Gatehouse.Text`'s list, and the code point just below and just above it
- **WHEN** each code point is passed to the step's matcher and, as a one-line message, to the helper
- **THEN** both refuse every code point inside a range, both accept U+03FF, U+0530, U+1C7F, U+1C90, U+2DDF, U+2E00, U+A63F and U+A6A0, and the test fails when the helper's lead byte class is narrowed back to `[\320-\323]`

#### Scenario: the hook's pattern is the generated one {#verification/FR-1053/S3}
- **GIVEN** the helper's pattern between its marker lines
- **WHEN** the test compares it with the pattern `Gatehouse.Text` generates from its list
- **THEN** they are equal, and adding a range to the list without regenerating the helper fails the test naming the helper's file

### Requirement: `verification/FR-1031` - a draft's colliding ids are renumbered at the trial merge

When a lane's draft change holds a requirement id that the merged base
also holds for different text, the trial merge SHALL move the lane's id
to the next free id of its namespace in every file of that change and in
the lane's tests and contract draft, in one commit. An id of an approved
or archived change SHALL NOT be renumbered; the trial merge SHALL fail
naming it.

#### Scenario: a draft id taken on the base {#verification/FR-1031/S1}
- **GIVEN** a lane whose draft change adds `platform/FR-200` while the base has since added `platform/FR-200` in another change, and the next free id is `platform/FR-201`
- **WHEN** the trial merge runs
- **THEN** the lane's change, its tests and its contract draft name `platform/FR-201`, one commit holds the move, and `mix gatehouse.openspec.ids` reports 0 collisions

#### Scenario: an approved id taken {#verification/FR-1031/S2}
- **GIVEN** the collision of S1 where the lane's change has `status: approved`
- **WHEN** the trial merge runs
- **THEN** it fails, naming the id and both changes, and renumbers nothing

### Requirement: `verification/FR-1181` - the source cache is read only by the tree that wrote it

The source cache SHALL name each scan file by the scan and the project
root, so a run SHALL read only scan files written under its own root, and
a scan file under another root SHALL be removed when the same scan is
saved, as `verification/FR-902` removes one under another module hash.

#### Scenario: a scan file cloned from another tree is not read and ends gone {#verification/FR-1181/S1}
- **GIVEN** a scan file under the name a tree without the root hash would use, holding a row for an existing file
- **WHEN** a run fetches that file and saves the scan
- **THEN** the fetch scans the file instead of returning the cloned row, and the cloned scan file no longer exists

### Requirement: `verification/FR-1178` - an approved change is checked against its base before its first turn

A readiness check SHALL read each open numbered task of a change against
a tree without compiling it or using the network, and SHALL report: a
`mix` task named in the task's Verify text that the tree does not define
(`error`); a task text that waits for a change to land that is open with
an open task, or a `depends_on` dependency that is not met
(`verification/FR-1293`) (`error`); and a task without a `{tokens: N}`
estimate (`warning`). A Mix task SHALL count as defined when the tree
defines it, when it is a built-in or alias, or when a task of the same
change outside a Verify text names it. `mix gatehouse.openspec.approve`
SHALL print the findings of each change it approves or would approve and
SHALL NOT refuse an approval for one. The loop SHALL start no model turn
for a task with an `error` finding of the first two kinds, SHALL record a
`skipped` event with the reason, and SHALL go on to the next task.

#### Scenario: a Mix task the tree does not define {#verification/FR-1178/S1}
- **GIVEN** a task whose Verify names `mix gatehouse.flake --load 2` and a tree with no such task
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for the task naming `gatehouse.flake`

#### Scenario: a defined, built-in, alias or self-created task {#verification/FR-1178/S2}
- **GIVEN** Verify steps naming a task the tree defines, `mix test`, an alias of a `mix.exs`, and a task that an earlier task of the same change adds
- **WHEN** the check reads the change
- **THEN** it reports no finding for any of them

#### Scenario: a task that waits for an open change {#verification/FR-1178/S3}
- **GIVEN** task 1.1 "After `x` lands, ...", `openspec/changes/x` present with an open task, and a change that depends on the open change `y`, which has an open task and none of whose requirement ids or modules the change names
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for 1.1 naming `x` and one for the dependency `y`; once every task of `x` is ticked the 1.1 finding is gone

#### Scenario: a missing estimate is a warning {#verification/FR-1178/S4}
- **GIVEN** a task with no `{tokens: N}`
- **WHEN** the check reads the change
- **THEN** it reports a `warning` finding for the task and no `error`

#### Scenario: approval prints the findings and still approves {#verification/FR-1178/S5}
- **GIVEN** a draft that validates, with one task naming an undefined Mix task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the change is approved and the output holds a line naming the task and the Mix task

#### Scenario: the loop parks the task before a turn {#verification/FR-1178/S6}
- **GIVEN** tasks 1.1 naming an undefined Mix task in its Verify and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 with the Mix task, and the loop ends `waiting`

### Requirement: `verification/FR-1180` — a gate run since a ref is scoped by the paths changed since it

`mix gatehouse.run GATE --since REF`, and `mix prepush --since REF` through
the alias, SHALL scope every step of a gate other than `precommit` by the
paths changed between the commit REF names and the working tree, committed
or not, as `precommit` scopes them by its diff: a step whose `paths:` or
planner the changed paths cannot reach SHALL end `unaffected`, and a
content-read step SHALL read the changed files only. The diff SHALL start
at the commit REF names, never at an upstream of REF. The run SHALL run
every step whole, and say why, when REF names no commit, REF is no
ancestor of HEAD, the diff cannot be read, or a changed path is
`.gatehouse.exs` or a file `tests: [globals:]` names. A run scoped this way
SHALL record no commit pass in the gate's ledger, so `mix gatehouse.passed`
and `mix gatehouse.passed.import` never take it for a whole run; a run
that fell back to whole SHALL record its pass as a run without `--since`
does. Without `--since` the gate SHALL run as before.

#### Scenario: steps the changed paths do not reach are unaffected {#verification/FR-1180/S1}
- **GIVEN** a repository at commit G with a step scoped to `lib/**` and a whole step, and a commit after G that changes `notes.md`
- **WHEN** `prepush --since G` runs
- **THEN** only the whole step runs, the output names one changed path, and no prepush pass is recorded for HEAD; after a commit that changes `lib/a.ex` both steps run, and a branch named for G whose upstream HEAD holds gives the same result

#### Scenario: a changed global runs every step whole {#verification/FR-1180/S2}
- **GIVEN** a repository at commit G and a commit after G that changes `mix.lock`, `config/runtime.exs` or `.gatehouse.exs`
- **WHEN** `prepush --since G` runs
- **THEN** every step runs, the output says every step runs whole and names the changed file, and the pass is recorded

#### Scenario: a ref that is no ancestor runs every step whole {#verification/FR-1180/S3}
- **GIVEN** a REF on a side branch HEAD does not hold, or a REF that names no commit
- **WHEN** `prepush --since REF` runs
- **THEN** every step runs and the output says REF is no ancestor of HEAD

### Requirement: `verification/FR-1179` - a test or gate VM halts at a memory ceiling

Every test VM bootstrapped through `Gatehouse.Tests.Recorder.attach/0`
(directly or through the test kit) and the VM of `mix gatehouse.run`
SHALL run one watchdog that samples the VM's total memory every 500 ms
and, when it passes the ceiling, SHALL print to stderr the ceiling, the
total, the command and directory the VM runs, its memory by kind
(processes, binary, ets) and its five largest processes, each with its
label (the current test), registered name, labelled caller or initial
call, and SHALL halt with status 137. The ceiling SHALL be
`GATEHOUSE_VM_CEILING` in MB when set, else the least of 8 GB, a
quarter of the machine's RAM and half of the seat's share, the least of the machine's RAM and each numeric `memory.high` or `memory.max` up the run's own control group, else 8 GB. A VM under its ceiling SHALL
run untouched. In a test VM every process spawned after the bootstrap
SHALL carry the step heap cap of `verification/FR-904`
(`GATEHOUSE_HEAP_CAP`, else 4 GB) with kill, so one runaway process is
killed and the VM goes on.

#### Scenario: a VM over its ceiling halts with the message {#verification/FR-1179/S1}
- **GIVEN** a VM whose watchdog ceiling is its current total plus 200 MB
- **WHEN** a process labelled `:runaway` builds a 480 MB list
- **THEN** the VM halts with status 137, and stderr names the total, the ceiling, `GATEHOUSE_VM_CEILING`, the memory by kind and `:runaway` among the largest processes

#### Scenario: a VM under its ceiling runs untouched {#verification/FR-1179/S2}
- **GIVEN** a VM with the default ceiling
- **WHEN** it runs for more than two samples
- **THEN** it exits 0 and prints nothing of the watchdog

#### Scenario: a runaway process is killed by the heap cap {#verification/FR-1179/S3}
- **GIVEN** a test VM's watchdog with `GATEHOUSE_HEAP_CAP=64`
- **WHEN** a process builds a list past 64 MB
- **THEN** that process exits `:killed`, the kill report says the maximum heap size was reached, and the VM goes on and exits 0

#### Scenario: the env var sets the ceiling {#verification/FR-1179/S4}
- **GIVEN** `GATEHOUSE_VM_CEILING=4096`, or no env var on machines of 36 GB, 16 GB and unknown RAM
- **WHEN** the ceiling is read
- **THEN** it is 4096 MB, or 8 GB, 4 GB and 8 GB; and with `GATEHOUSE_VM_CEILING=1` the watchdog's start halts the VM at once, naming the 1 MB ceiling

#### Scenario: the test bootstrap and the gate runner start it {#verification/FR-1179/S5}
- **GIVEN** a package suite started through `Gatehouse.Tests.Recorder.attach/0`, and `mix gatehouse.run` in a VM with `GATEHOUSE_VM_CEILING=1`
- **WHEN** each starts
- **THEN** the suite's VM has the watchdog and the default heap cap with kill, and the gate runner halts with the ceiling message before it reads its arguments

#### Scenario: the ceiling follows the seat's share {#verification/FR-1179/S6}
- **GIVEN** no `GATEHOUSE_VM_CEILING`, a machine of 64 GB and a run slice whose `memory.max` is 8 GB
- **WHEN** the ceiling is read
- **THEN** it is 4 GB, half of the slice's 8 GB

### Requirement: `verification/FR-1208` - an overlong subject is folded into the body

When a commit subject is longer than 72 characters and holds a space at or
before column 68, the message repair SHALL cut the subject at the last such
space, end it with " ...", and insert a first body line of "..." followed by
the rest of the subject, then a blank line, above the body as typed. Words
SHALL not change. A subject with no such space, and a merge, revert or
autosquash subject, SHALL be left as typed.

#### Scenario: an 85-character subject {#verification/FR-1208/S1}
- **GIVEN** a message whose subject is 85 characters of words and whose body has one paragraph
- **WHEN** the repair runs
- **THEN** the subject is at most 72 characters ending " ...", the first body line starts with "..." and holds the rest, a blank line follows, then the paragraph as typed, and the commit-msg check passes

#### Scenario: one long token {#verification/FR-1208/S2}
- **GIVEN** a subject that is one 90-character token
- **WHEN** the repair runs
- **THEN** the message is unchanged and the check warns of its length (`gates/FR-1994`)

#### Scenario: a merge subject {#verification/FR-1208/S3}
- **GIVEN** a subject `Merge branch '...'` of 80 characters
- **WHEN** the repair runs
- **THEN** it is unchanged

### Requirement: `verification/FR-1209` - the protected-path guard parses commands without failing

The plugin's protected-path guard SHALL split a Bash command into shell
words by shell quoting rules, without compiling any part of the command into
a pattern, and SHALL find each write target of a redirection or of a
writing command. It SHALL deny a target that resolves under one of the
repository's `readonly:` paths and allow every other resolved target. A
target holding a variable or command substitution SHALL be denied only when
its literal text names a read-only path. Text it cannot split SHALL be
judged by the same literal rule, and the guard SHALL never exit with an
error of its own.

#### Scenario: a bracket in a pattern {#verification/FR-1209/S1}
- **GIVEN** the command `grep -n "a\[0\]" lib/x.ex > /tmp/out.txt`
- **WHEN** the guard judges it
- **THEN** it allows it and exits 0

#### Scenario: a variable target outside {#verification/FR-1209/S2}
- **GIVEN** `S=/tmp/scratch; cmd > $S/out.json` and a read-only list of `openspec/specs/`
- **WHEN** the guard judges it
- **THEN** it allows it

#### Scenario: a read-only target {#verification/FR-1209/S3}
- **GIVEN** `echo x >> openspec/specs/testing/spec.md`, and `sed -i '' s/a/b/ openspec/specs/testing/spec.md`
- **WHEN** the guard judges each
- **THEN** it denies both, naming the path

#### Scenario: an unbalanced quote {#verification/FR-1209/S4}
- **GIVEN** a command with an unbalanced quote whose text names `openspec/specs/x.md`, and another whose text names no read-only path
- **WHEN** the guard judges each
- **THEN** it denies the first and allows the second, and neither run crashes

### Requirement: `verification/FR-1290` - the pre-commit hook formats only the formatter's inputs

Of the staged files `verification/FR-1101` names, the `pre-commit` hook
gatehouse ships SHALL format, check and stage only those the project's
formatter inputs match: the files `mix format` with no file argument
would format, by the root `.formatter.exs` and the formatter files its
`subdirectories` name. It SHALL commit every other staged file byte for
byte as staged, with no refusal and no line in its output, in a merge
commit as in any other. When no staged file is an input, it SHALL exit 0
without starting `mix`. Membership SHALL be decided without loading the
Mix project, so the check starts no compile.

#### Scenario: a staged file outside the inputs is left unchanged {#verification/FR-1290/S1}
- **GIVEN** a fixture Mix project with the shipped hooks, a `.formatter.exs` whose inputs are `*.exs` and `lib/**/*.ex`, a `mix` on the PATH that records its calls, and a staged, unformatted `openspec/changes/c/contract/a_test.exs` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is made, the committed `openspec/changes/c/contract/a_test.exs` equals its staged copy byte for byte, the hook's output does not name it, and `mix` was not started

#### Scenario: an input file is still formatted {#verification/FR-1290/S2}
- **GIVEN** the fixture of S1 whose `.formatter.exs` also names `priv/*/migrations` in `subdirectories`, with a `priv/repo/migrations/.formatter.exs` whose inputs are `*.exs`, and staged, unformatted `lib/a.ex`, `priv/repo/migrations/1_a.exs` and `openspec/changes/c/contract/a_test.exs`, none with unstaged edits
- **WHEN** it commits
- **THEN** the committed `lib/a.ex` and `priv/repo/migrations/1_a.exs` pass `mix format --check-formatted`, the committed contract test equals its staged copy byte for byte, and the one recorded `mix format` call names `lib/a.ex` and `priv/repo/migrations/1_a.exs` and no other file

#### Scenario: a merge commit keeps a merged file outside the inputs {#verification/FR-1290/S3}
- **GIVEN** the fixture of S1 with a branch `side` that adds an unformatted `openspec/changes/c/contract/a_test.exs`, committed without hooks, and one further commit on `main`
- **WHEN** `git merge --no-ff --no-commit side` runs on `main` and then `git commit` concludes the merge
- **THEN** the merge commit is made with two parents and its `openspec/changes/c/contract/a_test.exs` equals the copy on `side` byte for byte

#### Scenario: a partly staged file outside the inputs is not refused {#verification/FR-1290/S4}
- **GIVEN** the fixture of S1 with an unformatted `openspec/changes/c/contract/a_test.exs` staged and a further edit to it left unstaged
- **WHEN** it commits
- **THEN** the commit is made with the staged copy byte for byte, the working copy keeps the unstaged edit, and the hook's output names no `mix format` command

### Requirement: `verification/FR-1300` - a checkout names its own kit checkout

A file named `lagrange-path` in a checkout's own git directory (`git
rev-parse --git-dir`, one per worktree) SHALL name the kit checkout for
that checkout, as one absolute path on its first line. Each hook of the
`gatehouse-openspec` plugin that runs `mix` in a checkout SHALL run it
with `LAGRANGE_PATH` set from that checkout's file when the file names an
existing directory, else with the `LAGRANGE_PATH` it inherited, and the
`SessionStart` hook SHALL export the session checkout's value to the
session. A file naming no existing directory SHALL be ignored, and the
hook's context SHALL name the file and the path. `mix gatehouse.lane.new
--kit PATH` SHALL write the new worktree's file with `PATH` made absolute,
and SHALL refuse, creating nothing, a `PATH` that is not a directory.

#### Scenario: each checkout's gate runs with its own kit {#verification/FR-1300/S1}
- **GIVEN** a session whose environment sets `LAGRANGE_PATH=/kit/a`, gated fixture worktrees W and V of one repository, W's git directory holding `lagrange-path` with `/kit/b` (an existing directory) and V's holding none, and a `mix` stub that records `LAGRANGE_PATH`
- **WHEN** the commit hook grades `git -C W commit -m x` and then `git -C V commit -m x`
- **THEN** the stub recorded `/kit/b` for W and `/kit/a` for V

#### Scenario: the session gets the worktree's kit {#verification/FR-1300/S2}
- **GIVEN** W of S1 and a `CLAUDE_ENV_FILE`
- **WHEN** a session opens in W
- **THEN** the env file exports `LAGRANGE_PATH=/kit/b`, and the preparation steps recorded `/kit/b`

#### Scenario: a stale file is ignored and named {#verification/FR-1300/S3}
- **GIVEN** W's file naming a directory that does not exist
- **WHEN** a session opens in W
- **THEN** the steps run with the inherited `LAGRANGE_PATH`, nothing is exported for it, and the context names the file and the missing path

#### Scenario: a lane is created on a kit checkout {#verification/FR-1300/S4}
- **WHEN** `mix gatehouse.lane.new x --kit ../kit` runs from a fixture checkout beside an existing `../kit`
- **THEN** the new worktree's git directory holds `lagrange-path` with the absolute path of `../kit`, its main checkout's git directory holds no such file, and `git status` in the worktree is clean

#### Scenario: a missing kit refuses the lane {#verification/FR-1300/S5}
- **WHEN** `mix gatehouse.lane.new x --kit /no/such/dir` runs
- **THEN** it exits non-zero naming `/no/such/dir`, and no branch or directory was created

### Requirement: `verification/FR-1186` - a lane is cut from the base's upstream

`mix gatehouse.lane.new NAME` without `--base` SHALL cut the lane from the
upstream of the configured base branch (`BASE@{upstream}`) when it has one,
and from the local base branch only when it has none. The local base branch
SHALL NOT be the default start of a lane while its upstream exists.

#### Scenario: a local main behind its upstream {#verification/FR-1186/S1}
- **GIVEN** a local `main` 53 commits behind `origin/main`
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane's branch starts at `origin/main`

#### Scenario: a base with no upstream {#verification/FR-1186/S2}
- **GIVEN** a repository whose base branch has no upstream
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane starts at the local base branch

### Requirement: `verification/FR-1302` - a person's test rewrite is the baseline for its file

For each test file the `Gatehouse.SourceRules.TestIntegrity` rule
judges, it SHALL find the last commit between the base and HEAD that
touched the file and is a person commit: it has one parent and carries
the trailers `Approved-By: person`, `Approval-Rule: by-name` and a
non-empty `Person:`. When there is one, the rule SHALL count the file's
removed and added assertion lines, and judge whether the file changed
with no implementation file, over the range from that commit to the
work tree instead of from the base (`verification/FR-1002`), so a later
agent commit does not move the baseline back. With no such commit the
base stays the baseline. Each file SHALL be measured on its own. The
step SHALL name each file it measured from a person commit, with the
commit and the `Person:` value.

#### Scenario: a person's rewrite does not block a later agent commit {#verification/FR-1302/S1}
- **GIVEN** a lane with a person commit that removes 42 assertion lines from a test file and adds 10, and no later change to that file
- **WHEN** an agent commits another file and the step runs
- **THEN** the step finds nothing for that file and names the person commit it measured from

#### Scenario: an agent edit after the person commit is still measured {#verification/FR-1302/S2}
- **GIVEN** the lane of S1 and an agent diff that removes three more assertion lines from that file and adds one
- **WHEN** the step runs
- **THEN** the step blocks naming the file and the counts 3 and 1, measured from the person commit

#### Scenario: trailers alone must be complete {#verification/FR-1302/S3}
- **GIVEN** the lane of S1 with the person commit's message carrying `Approved-By: orchestrator`, or `Approved-By: person` without `Approval-Rule: by-name`, or an empty `Person:`
- **WHEN** an agent commits another file and the step runs
- **THEN** the step blocks that file as `verification/FR-1002/S1` says, measured from the base

#### Scenario: files are measured one by one {#verification/FR-1302/S4}
- **GIVEN** a person commit that rewrites test file A, then an agent commit that removes assertion lines from test file B, which no person commit touched
- **WHEN** the step runs
- **THEN** file A is measured from the person commit and file B from the base, so the step blocks B and not A

#### Scenario: an agent commit after the person commit keeps the person baseline {#verification/FR-1302/S5}
- **GIVEN** the lane of S1 and a later agent commit that edits the same file, adding as many assertion lines as it removes
- **WHEN** an agent commits again and the step runs
- **THEN** the step finds nothing for that file and still names the person commit

### Requirement: `verification/FR-1022` — a module an open change uses and another adds is a dependency

`mix gatehouse.openspec.status` SHALL report an open change A that uses
a module the tree does not define while an open change B's contract lists
it under `resources:` with `operation: added`, when B is not reachable
from A through `depends_on`, naming A, B and the module. A use SHALL be a
backticked module name in A's proposal, design, tasks or specs outside
fenced code, or a relationship `destination:` in A's contract. A module
SHALL count as defined only when it is one the tree defines by that exact
name. Two open contracts adding one module SHALL be reported naming both.
These findings SHALL block when `GATEHOUSE_ACTOR` is `agent` and warn
otherwise.
`--fix` SHALL add B to A's `depends_on` and change nothing else in the
file, and SHALL add nothing that would close a cycle.

#### Scenario: a missing dependency {#verification/FR-1022/S1}
- **GIVEN** open change B whose contract adds `App.Ledger`, and open change A whose tasks name `App.Ledger` and whose `depends_on` is empty
- **WHEN** the status check runs
- **THEN** it warns naming A, B and `App.Ledger`, the same tree blocks with `GATEHOUSE_ACTOR=agent`, and after `--fix` A's `depends_on` holds B and its other lines are unchanged

#### Scenario: reached through another change {#verification/FR-1022/S2}
- **GIVEN** A depends on C and C depends on B, which adds the module A names
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: a module already in the tree {#verification/FR-1022/S3}
- **GIVEN** A names `App.Accounts`, which the tree defines, and B's contract lists it as `modified`
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: two adders {#verification/FR-1022/S4}
- **WHEN** two open contracts both add `App.Ledger`
- **THEN** the check reports both changes, and `--fix` adds no dependency for that module

#### Scenario: a prefix is not a definition {#verification/FR-1022/S5}
- **GIVEN** the tree defines `X.App.Ledger.Y`, B's contract adds `App.Ledger`, and A names `App.Ledger`
- **WHEN** the status check runs
- **THEN** it reports A, B and `App.Ledger`

#### Scenario: a fix that would close a cycle {#verification/FR-1022/S6}
- **GIVEN** B depends on A, and A names a module B adds
- **WHEN** `--fix` runs
- **THEN** A's `depends_on` is unchanged, and the cycle finding names A and B

### Requirement: `verification/FR-1025` — a change's locks are derived from its contract

`mix gatehouse.openspec.locks [CHANGE...] [--json]` SHALL print, for each
open change, a shape lock on each resource its contract lists with
`operation: modified` or `removed`. A resource the contract adds SHALL
take no lock.

#### Scenario: a shape change {#verification/FR-1025/S1}
- **GIVEN** a contract that lists the existing `App.Stock.Item` as `modified` with one added attribute, and adds `App.Stock.Lot`
- **WHEN** `locks` runs for the change
- **THEN** it prints a shape lock on `App.Stock.Item` and nothing for `App.Stock.Lot`

### Requirement: `verification/FR-1032` - a change that writes a resource it does not reshape takes a write lock

A contract SHALL be able to list, under `writes:`, resources whose rows
the change posts or reposts without changing their shape, each with a
`reason:`. `mix gatehouse.openspec.locks` SHALL print a shared write lock
for each such resource, and SHALL report two open changes as conflicting
when one holds a shape lock and the other a write lock on the same
resource and neither is reachable from the other through `depends_on`.
Two write locks on one resource SHALL NOT conflict.

#### Scenario: a repost beside a reshape {#verification/FR-1032/S1}
- **GIVEN** open change A whose contract lists `App.Stock.Movement` as `modified`, and open change B whose contract lists it under `writes:` with a reason
- **WHEN** `locks --json` runs
- **THEN** it prints a shape lock for A, a write lock for B, and one conflict naming A, B and `App.Stock.Movement`

#### Scenario: ordered changes do not conflict {#verification/FR-1032/S2}
- **GIVEN** the changes of S1, with B depending on A
- **WHEN** `locks --json` runs
- **THEN** it prints both locks and no conflict

#### Scenario: two writers share {#verification/FR-1032/S3}
- **GIVEN** two open changes both listing `App.Stock.Movement` under `writes:` and neither modifying it
- **WHEN** `locks --json` runs
- **THEN** it prints two write locks and no conflict

### Requirement: `verification/FR-1303` - a product names the implementation files of the rewrite check

`source_rules: [integrity: [code: globs]]` in `.gatehouse.exs` SHALL name the
files whose change makes a changed existing test no rewrite under
`verification/FR-1002`. Without the key the rule SHALL stay a file under a
`lib/` directory, the repository's `.githooks/`, or a `priv/` directory outside
its `test*` and `fixtures` entries. The finding SHALL name the globs it read.

#### Scenario: a tools file counts as code {#verification/FR-1303/S1}
- **GIVEN** `code: ["lib/**", "priv/**", "tools/**"]` and a diff that changes `test/gates/x_test.exs` and `tools/gates/x.ex`
- **WHEN** the check runs as an agent
- **THEN** it reports no rewrite

#### Scenario: the default and the finding text {#verification/FR-1303/S2}
- **GIVEN** no `code:` key and the same diff
- **WHEN** the check runs as an agent
- **THEN** it reports the rewrite and the message names `lib/`, `priv/` and `.githooks/`

### Requirement: `verification/FR-1309` - a change the diff does not touch and the host cannot grade is a warning, not a red

`mix gatehouse.openspec.ash_verify CHANGE --base REF` SHALL, when the only
reason it cannot grade is a missing capability (`verification/FR-1079`)
and the diff from REF touches no file under the change's directory, no
scenario's test file and no source file of a module the contract's
resources name, print one line `warning: CHANGE cannot be graded here,
missing: NAMES; the diff does not touch it` and exit 0. With such a diff,
any other reason it cannot grade, or no `--base`, the task SHALL exit as
`verification/FR-1078` says.

#### Scenario: an untouched change that needs a browser {#verification/FR-1309/S1}
- **GIVEN** a change whose contract requires `chrome`, a probe for `chrome` that answers `false`, and a diff from the base that touches only `lib/other.ex`
- **WHEN** the task runs with `--base` that base
- **THEN** it exits 0 and prints one warning line naming the change and `chrome`

#### Scenario: a touched change still cannot be graded {#verification/FR-1309/S2}
- **GIVEN** the same change and probe, and a diff that touches a file under the change's directory
- **WHEN** the task runs with `--base`
- **THEN** it exits 3 and lists `chrome` as missing

#### Scenario: a touched resource source {#verification/FR-1309/S3}
- **GIVEN** the same change and probe, and a diff that touches the source file of a module the contract's resources name
- **WHEN** the task runs with `--base`
- **THEN** it exits 3

#### Scenario: an unknown capability is never a warning {#verification/FR-1309/S4}
- **GIVEN** a change whose contract requires `quantum-annealer`, which no probe answers for, and a diff that touches only `lib/other.ex`
- **WHEN** the task runs with `--base`
- **THEN** it exits 3 and lists `quantum-annealer` under `unknown_capabilities`

#### Scenario: no base keeps today's exit {#verification/FR-1309/S5}
- **GIVEN** the change of S1
- **WHEN** the task runs with no `--base`
- **THEN** it exits 3

### Requirement: `verification/FR-1293` - a dependency is met once what the dependent cites from it has landed

A dependency D in the `depends_on` of a change C SHALL be met when D is archived, when every task of D is ticked on the tree, or when C cites at least one anchor of D and every anchor of D that C cites has landed. An anchor of D SHALL be a requirement id that D's delta adds or modifies, or a module that D's contract lists under `resources:`, and C SHALL cite it when C's proposal, design, tasks or delta names it. A cited requirement id SHALL have landed when at least one task of D names it and every task of D that names it is ticked on the tree; a cited module, when the tree defines it. The roadmap, the readiness check and the watch's start rule SHALL treat a met dependency as they treat an archived one. An archive step SHALL archive C only after each dependency is archived whose requirement C's delta modifies.

#### Scenario: a dependency with every task ticked {#verification/FR-1293/S1}
- **GIVEN** approved A with every task ticked and not archived, and approved B depending on A
- **WHEN** the roadmap is built
- **THEN** B is in wave 0 and startable, and the readiness check reports no dependency finding for B

#### Scenario: a cited requirement whose tasks are ticked {#verification/FR-1293/S2}
- **GIVEN** open A whose delta adds requirements R1 and R2, A's ticked task 1.1 naming R1 and open task 2.1 naming R2, approved B whose tasks name R1 only, and approved C whose design names R2, both depending on A
- **WHEN** the roadmap is built
- **THEN** B is startable, and C waits on A with the reason naming R2 and task 2.1

#### Scenario: a cited module the tree defines {#verification/FR-1293/S3}
- **GIVEN** open A with an open task whose contract lists `App.Ledger`, a tree that defines `App.Ledger`, and approved B depending on A whose tasks name `App.Ledger`
- **WHEN** the roadmap is built
- **THEN** B is startable

#### Scenario: nothing cited waits for the whole dependency {#verification/FR-1293/S4}
- **GIVEN** open A with one ticked and one open task, and approved B depending on A that names none of A's requirement ids or modules
- **WHEN** the roadmap is built and the readiness check reads B
- **THEN** B waits on A, and the check reports "depends on A, which has not landed"

#### Scenario: archive order is kept {#verification/FR-1293/S5}
- **GIVEN** A with every task ticked whose archive is refused, and B with every task ticked whose delta modifies a requirement A adds, both on the tree and neither archived
- **WHEN** `mix gatehouse.openspec.archive_ready` runs
- **THEN** neither A nor B is archived, and B's reason names A

### Requirement: `verification/FR-1294` - each dependency edge is backed by what the change cites

The status check SHALL warn for each `depends_on` edge from a change C to an open change D when C cites no anchor of D (`verification/FR-1293`) and C's `proposal.md` does not name D, naming C, D and the anchors D has. `mix gatehouse.openspec.status --fix` SHALL drop each such edge from C's `depends_on` and leave every other line of C's metadata as it was. An edge to an archived change and a backed edge SHALL NOT be dropped. `mix gatehouse.openspec.approve` SHALL print the unbacked edges of each change it approves and SHALL NOT refuse the approval for one.

#### Scenario: an unbacked edge {#verification/FR-1294/S1}
- **GIVEN** approved B depending on open A, where B names no requirement id or module of A and B's proposal does not name A
- **WHEN** the status check runs, then `mix gatehouse.openspec.status --fix`
- **THEN** the check warns naming B and A and exits 0, and after `--fix` B's `depends_on` no longer holds A and B's other metadata lines are unchanged

#### Scenario: an edge the proposal names {#verification/FR-1294/S2}
- **GIVEN** the tree of S1, with B's proposal saying that B comes after A
- **WHEN** the status check runs with `--fix`
- **THEN** it reports nothing for the edge and B's `depends_on` still holds A

#### Scenario: an inferred edge stays {#verification/FR-1294/S3}
- **GIVEN** open A whose contract lists `App.Ledger`, the tree not defining `App.Ledger`, and B whose tasks name `App.Ledger` and whose `depends_on` is empty
- **WHEN** the status check runs with `--fix` twice
- **THEN** after the first run B depends on A, and the second run changes nothing and reports nothing for the edge

#### Scenario: approval prints the edge and approves {#verification/FR-1294/S4}
- **GIVEN** a draft B that validates, with an unbacked edge to A
- **WHEN** `mix gatehouse.openspec.approve` runs on B
- **THEN** B is approved, and the output holds a line naming B, A and that B cites nothing of A

### Requirement: `verification/FR-1295` - the dependency chains are measured and their ceilings only fall

`mix gatehouse.openspec.roadmap --chains` SHALL print, from the tree: the open changes by status; the changes waiting on an unmet dependency and their share of the open changes; the count of changes at each depth, a change with no unmet dependency being at depth 1; the longest chain with its first and last change; the changes with every task ticked that are not archived; and the five changes with the most changes waiting on them transitively, each with its direct dependents and its ticked and total tasks. `--rule archived` SHALL print the same figures reading a dependency as met only when it is archived, `--json` SHALL print them as JSON, and neither SHALL write a file. `ops/baselines/blocked_share.ceiling` and `ops/baselines/longest_chain.ceiling` SHALL be scalar ceilings that `--chains --write` only lowers. The process check SHALL report a diff that takes a figure above its ceiling, naming the edges the diff adds, as a warning for a person and as an error under `GATEHOUSE_ACTOR=agent`.

#### Scenario: the figures of a tree {#verification/FR-1295/S1}
- **GIVEN** archived A; approved B with an open task depending on A; approved C depending on B; approved D with every task ticked; approved E depending on D
- **WHEN** `mix gatehouse.openspec.roadmap --chains --json` runs
- **THEN** it prints 4 open changes, all approved; 1 waiting (25%); depth 1: 3 and depth 2: 1; the longest chain of 2 from C to B; 1 change with every task ticked not archived (D); B first among the changes others wait on, with 1 direct dependent and 0 of 1 tasks ticked; and no file changed

#### Scenario: today's rule reproduced {#verification/FR-1295/S2}
- **GIVEN** the tree of S1
- **WHEN** the task runs with `--chains --rule archived`
- **THEN** it prints 2 waiting (50%), C and E, and the longest chain of 2

#### Scenario: a raise in a diff {#verification/FR-1295/S3}
- **GIVEN** `longest_chain.ceiling` at 2 on the base, and a diff that adds C to the `depends_on` of approved F so the longest chain is 3
- **WHEN** the process check runs, once with `GATEHOUSE_ACTOR=agent` and once without
- **THEN** both runs name F, C, the figure 3 and the ceiling 2; the agent's run fails and the person's run warns and exits 0

#### Scenario: a ceiling only falls {#verification/FR-1295/S4}
- **GIVEN** `longest_chain.ceiling` at 3
- **WHEN** `--chains --write` runs on a tree whose longest chain is 2, and later on one whose longest chain is 4
- **THEN** the ceiling reads 2 after the first run and still 2 after the second

### Requirement: `verification/FR-1342` - a draft's contract is the agent's to write

The `readonly` step and every plugin hook that refuses an agent's write
to a read-only path SHALL pass a write to a change's `contract.yaml`
when that change's `.openspec.yaml` reads `status: draft` in the working
tree and the compared commit holds the change as a draft or not at all;
the step compares with its base, a hook with `HEAD`. Every other write
to a change's `contract.yaml`, an archived change's included, SHALL be
judged as before.

#### Scenario: a new draft writes its contract {#verification/FR-1342/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml`, and an agent's diff that adds the change `x` at `status: draft` with its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it finds nothing for `openspec/changes/x/contract.yaml`

#### Scenario: an approved change's contract {#verification/FR-1342/S2}
- **GIVEN** the same setting, a base that holds the change `x` at `status: approved`, and an agent's diff that changes its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/x/contract.yaml` and the glob

#### Scenario: a status moved back to draft {#verification/FR-1342/S3}
- **GIVEN** the base of S2, and an agent's diff that sets `x` to `status: draft` and changes its `contract.yaml`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: a shell write to a draft's contract {#verification/FR-1342/S4}
- **GIVEN** the same setting and a checkout whose `HEAD` holds the change `x` at `status: draft` and the change `y` at `status: approved`
- **WHEN** an agent's Bash call writes `openspec/changes/<x>/contract.yaml` and another writes `openspec/changes/<y>/contract.yaml` by a redirection
- **THEN** the plugin's Bash guard passes the first and refuses the second

#### Scenario: an archived change's contract {#verification/FR-1342/S5}
- **GIVEN** `readonly:` holding `openspec/changes/**/contract.yaml`, and an agent's diff that changes `openspec/changes/archive/<x>/contract.yaml` whose `.openspec.yaml` reads `status: draft`
- **WHEN** the `readonly` step runs
- **THEN** it blocks naming `openspec/changes/archive/<x>/contract.yaml`

### Requirement: `verification/FR-1277` - a person raises a ceiling through a path the gates recognize

`mix gatehouse.ceiling.raise NAME VALUE --reason TEXT`, run by a person actor, SHALL write the ceiling file of NAME and one commit that changes only that file, with the trailers `Approved-By: person`, `Person:` and `Ceiling-Raise: NAME OLD NEW`, resolved by the same person check as `Gatehouse.OpenSpec.Approve`. The ceiling checks SHALL treat a raise from OLD to a value at most NEW as allowed when a commit of that shape lies between the base and the head, on any branch including `main` and in a detached checkout, and SHALL still fail every other raise. A commit with the trailer that changes any other file, raises by more than NEW, or was not made by a person SHALL NOT make a raise allowed. An `:agent` or `:runner` actor SHALL be refused by the task and nothing written. The path SHALL NOT depend on a change directory.

#### Scenario: a person's raise lands {#verification/FR-1277/S1}
- **GIVEN** a ceiling at 10 and a person who runs the task to raise it to 12
- **WHEN** the ceiling check runs on that commit in a detached checkout of `main`
- **THEN** it does not report a raise

#### Scenario: an agent is refused {#verification/FR-1277/S2}
- **GIVEN** an `:agent` actor
- **WHEN** it runs the task
- **THEN** the task exits 1 naming the actor and no file or commit changes

#### Scenario: a hand-edited raise stays a violation {#verification/FR-1277/S3}
- **GIVEN** an agent's commit that edits the ceiling file from 10 to 12 and carries a copied `Ceiling-Raise` trailer
- **WHEN** the check runs
- **THEN** it reports the raise, because the commit is not a person's

#### Scenario: a trailer does not widen {#verification/FR-1277/S4}
- **GIVEN** a person's commit with the trailer for 12 that also sets the ceiling to 15 and edits a source file
- **WHEN** the check runs
- **THEN** it reports the raise of the ceiling and the extra file

#### Scenario: a falling ceiling needs nothing {#verification/FR-1277/S5}
- **GIVEN** a commit that lowers a ceiling from 10 to 8 by any author
- **WHEN** the check runs
- **THEN** it reports nothing

### Requirement: `verification/FR-1307` - a hot gate step lists no directory inside an ignored tree

The `source_rules`, `registries` and `spec refs` steps SHALL each list no
directory inside a directory that git ignores in the tree they check, so
their file-system work does not grow with what that directory holds, and
SHALL report the same findings as on the same tree without the ignored
directories.

#### Scenario: source rules skip a large ignored tree {#verification/FR-1307/S1}
- **GIVEN** a fixture checkout with tracked `.ex` sources under `packages/`, an ignored `_build/` holding 2,000 nested directories of `.ex` files, and an ignored nested worktree under `.claude/` holding a copy of the tracked tree
- **WHEN** the `source_rules` step runs over it with a rule globbing `packages/**/*.ex` and `**/*.ex`, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and its findings equal those over the same checkout without the two directories

#### Scenario: registries skip a large ignored tree {#verification/FR-1307/S2}
- **GIVEN** the fixture of S1 with a registry setting whose roots glob `packages/*`
- **WHEN** the `registries` step runs over it, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and its findings equal those without the two directories

#### Scenario: spec refs skip a large ignored tree {#verification/FR-1307/S3}
- **GIVEN** the fixture of S1 with a living spec naming the glob refs `**/*.ex` and `packages/*/lib/**/*.ex`
- **WHEN** the `spec refs` step runs over it, its directory listings traced
- **THEN** no traced listing is inside `_build/` or the nested worktree, and neither ref is a finding

### Requirement: `verification/FR-1308` - the scan cache reads no tracked file git reports unchanged

`Gatehouse.SourceCache.fetch/4` SHALL look a file's cached result up by the
object id the run's git listing gives for it when git lists the file as
tracked and not modified, and SHALL read the file only when no result is
cached under that id. A modified, untracked or unlisted file, or a run
outside a git checkout, SHALL be read and keyed by its content hash as
before. A result SHALL equal the result a fresh scan of the file's current
content gives.

#### Scenario: a cached run on an unchanged tree reads no tracked file {#verification/FR-1308/S1}
- **GIVEN** a fixture checkout of 50 tracked `.ex` files whose scan results a first run cached, then one tracked file edited and not staged, and one untracked file added
- **WHEN** a second run scans every file, its file reads traced
- **THEN** it reads the edited and the untracked file only, and its results equal those of a run with an empty cache

### Requirement: `verification/FR-1427` — a moved test or a deleted duplicate is no weakening

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL read the whole diff, not each path alone. A `test "name"` header removed from one test file and added to another SHALL take its assertions with it: the removed assertion lines of the first that no identical added line of another file paid SHALL be paid by as many added lines of the second, and neither file SHALL then be a weakened or rewritten one. A deleted test file SHALL be accepted when every `@tag subject:` or `@tag scenario:` key it held is held by a test file the tree still has after the diff, and the step SHALL name that file. An assertion removed with no new home, and a deleted test with a key no other file holds, SHALL be refused as before.

#### Scenario: a whole test moved with its assertions reworded {#verification/FR-1427/S1}
- **WHEN** an agent's diff moves a `test` and its four assertion lines to a new file with the assertions reworded, and no `lib/` file changes
- **THEN** the step finds nothing

#### Scenario: a test moved with fewer assertions {#verification/FR-1427/S2}
- **WHEN** an agent's diff moves a `test` to a new file and the new file holds fewer assertion lines than the test lost
- **THEN** the step blocks and names the file and the lines that have no home

#### Scenario: a deleted duplicate whose scenario another file holds {#verification/FR-1427/S3}
- **WHEN** an agent's diff deletes a test file whose `@tag scenario:` key another test file holds
- **THEN** the step finds nothing and names the file that holds the key

#### Scenario: a deleted test whose scenario no file holds {#verification/FR-1427/S4}
- **WHEN** an agent's diff deletes a test file whose `@tag scenario:` key no other test file holds
- **THEN** the step blocks and names the deleted file

### Requirement: `verification/FR-1428` — a test file loads no path of a change that will move

`mix gatehouse.openspec.archive_ready CHANGE` SHALL give a reason for each line of a test or support file outside the change's directory that holds a path under `openspec/changes/CHANGE/` with `__DIR__` or `../` before it, naming the file and the line and saying to move the loaded file to `test/support`. `mix openspec.check` SHALL report each such line whose change is not an open change, archived or missing.

#### Scenario: a test loads a file of the change {#verification/FR-1428/S1}
- **WHEN** `archive_ready` runs on a change whose contract support file a test loads with `Code.require_file(..., __DIR__)`
- **THEN** it refuses and names the test file and line and `test/support`

#### Scenario: a test loads a file of a change that moved {#verification/FR-1428/S2}
- **WHEN** a test file loads a path under `openspec/changes/X/` and no open change X exists
- **THEN** `mix openspec.check` reports the file and line

### Requirement: `verification/FR-1395` - approval derives a missing proposed contract

When `mix gatehouse.openspec.approve` approves a change that has tasks and no
`proposed/contract.yaml`, it SHALL first write one with `status: draft`, the
change's level, version 1, empty `requires` and `resources`, and one scenario
per scenario id in the change's spec deltas, whose test path and app it reads
from the Verify line of the task that names that scenario. It SHALL print the
file it wrote. A scenario that no Verify line places SHALL be named with its
id in the refusal, and the change SHALL stay unapproved with the derived file
in place.

#### Scenario: a change with placeable scenarios is approved {#verification/FR-1395/S1}
- **GIVEN** a draft with tasks, no `proposed/contract.yaml`, two scenarios, and a task whose Verify line runs `packages/demo/test/demo_test.exs`
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it is approved, and its contract lists both scenario ids with test `test/demo_test.exs` and app `demo`

#### Scenario: an unplaced scenario is named {#verification/FR-1395/S2}
- **GIVEN** the same draft where one scenario is named by no task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it is not approved, the refusal names that scenario's id, and the derived file holds the other scenario

### Requirement: `verification/FR-1351` - reds are reported by cause, false reds apart

`mix gatehouse.metrics` SHALL report the red gate runs of the window by cause, each counted once in this order: `lost` and `environment` and `overload` by the run's class (`coding-loop/FR-354`) or its steps' status; `flaky` when every failed step has a `step_flake` on the same tree; `drift` when the same gate passed on the same tree before with a different `env` (`testing/FR-1387`); `defect` otherwise. It SHALL report flaky and overload together as false reds, and their share of all reds.

#### Scenario: a red on a known-green tree with a new toolchain is drift {#verification/FR-1351/S1}
- **GIVEN** gate `prepush` green on tree `t` with env `e1`, then red on `t` with env `e2` and no `step_flake`
- **WHEN** the metrics run
- **THEN** the red counts as `drift`, not `defect`

#### Scenario: a red that passes on rerun is a false red {#verification/FR-1351/S2}
- **GIVEN** 10 reds in a week: 6 with no rerun, 3 followed by a `step_flake` on the same tree, and 1 of class `load`
- **WHEN** the metrics run
- **THEN** they read 6 `defect`, 3 `flaky`, 1 `overload` and false reds 4 of 10

### Requirement: `verification/FR-1352` - a lane's setup is timed

`mix gatehouse.lane.new` SHALL append a `lane_setup` event for the lane with the seconds it spent creating the worktree, copying `deps/` and `_build/`, and running the session hook, and their total, and whether the build it copied was warm. `mix gatehouse.metrics` SHALL report the median and 90th percentile of the total per week.

#### Scenario: a new lane records each stage {#verification/FR-1352/S1}
- **GIVEN** a fixture checkout with a built `_build/`
- **WHEN** `mix gatehouse.lane.new l1` runs
- **THEN** one `lane_setup` event names lane `l1`, holds the three stage seconds summing to its total, and `warm` true

### Requirement: `verification/FR-1353` - task lines rewritten after a change started are counted

The metrics SHALL count, per change, the task lines of its `tasks.md` whose text changed in a commit after the change's first `lane_started` event, ignoring a change to the checkbox alone, beside the SCR files counted by `verification/FR-1130`.

#### Scenario: a ticked task is not a rewrite {#verification/FR-1353/S1}
- **GIVEN** change `c` whose lane started, then a commit ticking task 1.1 and a commit changing the text of task 1.2
- **WHEN** the metrics run
- **THEN** `c` reads 1 task rewritten after start

### Requirement: `verification/FR-1354` - tokens per landed task are reported by model

The metrics SHALL report, for the window, the tokens and list-price USD of `agent_usage` events per model, and each model's tokens over the window's landed tasks of `verification/FR-1132`, with unpriced usage shown as in `FR-1132`. Landing SHALL append one `task_landed` event per task it lands on main, with its repository, change, task, landed commit and the change's approval time, and the metrics SHALL take the window's landed tasks from these events when any are present, and from the git history of main otherwise.

#### Scenario: two models share one landed task {#verification/FR-1354/S1}
- **GIVEN** a window with 4 landed tasks and usage of 400 000 tokens on `opus-5` and 100 000 on `sonnet-5`
- **WHEN** the metrics run
- **THEN** they read 100 000 tokens per landed task for `opus-5` and 25 000 for `sonnet-5`

#### Scenario: landed tasks come from landing events {#verification/FR-1354/S2}
- **GIVEN** no git history and a window with 3 `task_landed` events of change `c` and 300 000 `opus-5` tokens
- **WHEN** the metrics run
- **THEN** they read 3 landed tasks for `c` and 100 000 tokens per landed task for `opus-5`

### Requirement: `verification/FR-1339` — a product's web layer prints dates through the kit

`Gatehouse.SourceRules.BespokeDate` SHALL report each line of code that calls `Calendar.strftime(` in the globs `source_rules: [bespoke_date: [sources:]]` names, by default each `*_web` app's `lib/` `.ex` and `.heex` files, naming `LagrangeWeb.Format.date/1` and `moment/1`. A moduledoc or a comment SHALL NOT be a finding.

#### Scenario: a hand-formatted date {#verification/FR-1339/S1}
- **GIVEN** a web app's live view and template that call `Calendar.strftime(`, and a non-web app that does too
- **WHEN** the rule runs over the web globs
- **THEN** it names the live view's and the template's lines, with `LagrangeWeb.Format`, and not the other app

#### Scenario: prose is not code {#verification/FR-1339/S2}
- **GIVEN** a module whose moduledoc and a comment name `Calendar.strftime(`
- **WHEN** the rule runs
- **THEN** it reports nothing

### Requirement: `verification/FR-1340` — the kit catalogue is read from source

`mix gatehouse.kit` SHALL print, for each module under the `kit: [paths:]` globs of `.gatehouse.exs` that defines a public function component, its name, its components as `<.name>` and the first paragraph of its `@moduledoc`, without compiling. A module with no function component, or whose `@moduledoc` is `false`, SHALL NOT be listed.

#### Scenario: a component module and a helper {#verification/FR-1340/S1}
- **GIVEN** a kit module with two public components, a private one and a non-component function, and a helper module with none
- **WHEN** `mix gatehouse.kit` runs
- **THEN** it prints the kit module, its two components and its first paragraph on one line, and not the helper

### Requirement: `verification/FR-1341` — a kit module states its purpose

`Gatehouse.Kit`, as a check, SHALL report each listed kit module whose `@moduledoc` is missing or empty, naming the module and its file.

#### Scenario: a kit module with no purpose {#verification/FR-1341/S1}
- **GIVEN** a kit module with an empty `@moduledoc`, one with none, one with a purpose and a hidden helper
- **WHEN** the check runs
- **THEN** it names the first two and not the others

### Requirement: `verification/FR-1292` - a declared append-only log merges by union

A product SHALL declare its append-only logs under `append_only:` in
`.gatehouse.exs`. A check SHALL fail for each tracked file that matches a
declared log and whose `git check-attr merge` value is not `union`,
naming the file and the `.gitattributes` line to add. A generated product
SHALL ship `.gitattributes` lines with `merge=union` for each log its
`.gatehouse.exs` declares.

#### Scenario: a declared log without the attribute {#verification/FR-1292/S1}
- **GIVEN** a repository that declares `docs/agents/measurements.md` append-only and tracks it with no `merge` attribute
- **WHEN** the check runs
- **THEN** it fails naming the file and the line `docs/agents/measurements.md merge=union`

#### Scenario: two lanes append to one log {#verification/FR-1292/S2}
- **GIVEN** a generated product and two branches that each append a row to `docs/agents/measurements.md`
- **WHEN** one branch is merged into the other
- **THEN** the merge stops on no conflict and the file holds both rows

### Requirement: `verification/FR-1240` - every derived checker kills its declaration mutant

Each law of a kit SHALL name the smallest declaration edit it must catch
(drop a policy, widen a constraint, add a transition, remove an identity,
swap a law's measure, remove a guard). The kit's own suite SHALL apply each
mutant to a fixture declaration, run the law over it, and fail unless the
law fails on the mutant and passes on the unmutated fixture. The failure
SHALL name the kit, the law's key and the mutant.

#### Scenario: a law that catches its mutant {#verification/FR-1240/S1}
- **GIVEN** a kit law "a policy refuses the actor kinds it does not name" with the mutant "drop the action's policy"
- **WHEN** the kit's suite runs
- **THEN** the law passes on the fixture, fails on the mutant, and the suite is green

#### Scenario: a law that misses its mutant {#verification/FR-1240/S2}
- **GIVEN** a law whose body is replaced by one that always passes
- **WHEN** the kit's suite runs
- **THEN** it fails naming the kit, the law's key and the mutant

### Requirement: `verification/FR-1241` - the kits' sources are in the default mutation scope

The default `mutation: [sources:]` SHALL include `test_kit/**/*.ex`
beside `lib/**/*.ex`, so a diff to a package's kit is mutated by
`mix gatehouse.mutate` with no setting, and the focus and the weekly
rotation (`verification/FR-1267`, `verification/FR-1268`) mutate kit code
once they exist. Fault injection into a kit SHALL run against the kit's
own suite, not a product's. No gate SHALL read the result
(`verification/FR-020`).

#### Scenario: a weakened kit body survives {#verification/FR-1241/S1}
- **GIVEN** a package with a kit and no `mutation:` settings of its own
- **WHEN** a diff deletes an assertion in a law body and `mix gatehouse.mutate` runs in that package
- **THEN** a mutant of the law body is listed among the survivors, the mutants it kills are caught by the kit's own suite, and the task exits 0

### Requirement: `verification/FR-1242` - precommit's real matrix calls cover every pair of dimension values

For an access matrix over the dimensions actor kind, tenant state, row
state and input class, precommit SHALL check `Ash.can?` for every cell and
SHALL make real calls for a strength-2 covering array of the dimensions:
every pair of values of any two dimensions appears in at least one real
call. An action fewer than two of whose dimensions have two values or more
has no pair to cover; `verification/FR-1239` decides its calls. The array
SHALL be the same for the same matrix. Prepush SHALL make
real calls for every cell. A real call that disagrees with the catalogue
SHALL fail and print the cell.

#### Scenario: pairs are covered {#verification/FR-1242/S1}
- **GIVEN** a fixture matrix of 3 actor kinds, 2 tenant states, 3 row states and 2 input classes (36 cells)
- **WHEN** precommit's profile builds the real calls
- **THEN** every pair of values of any two dimensions is in at least one call, and the calls are fewer than 36

#### Scenario: a pairwise fault is caught {#verification/FR-1242/S2}
- **GIVEN** a policy mutant that admits a clerk only on a closed tenant
- **WHEN** precommit's matrix runs
- **THEN** a real call disagrees with the catalogue and the failure prints the cell `clerk, closed`

#### Scenario: the same array twice {#verification/FR-1242/S3}
- **WHEN** precommit's profile builds the calls twice for one matrix
- **THEN** the two lists are equal

### Requirement: `verification/FR-1243` - identities refuse a collision and attributes round-trip

For each identity of a verified resource, the kit SHALL derive a test that
writes two records equal on the identity's keys in one tenant and expects
the second refused on the identity, and writes them in two tenants and
expects both accepted when the identity is tenant-scoped. For each
attribute, the kit SHALL derive a property that a drawn value written,
read back and cast is equal to the value written.

#### Scenario: an identity collision {#verification/FR-1243/S1}
- **GIVEN** a fixture resource with identity `:unique_code` on `code`
- **WHEN** its derived identity test runs
- **THEN** the second create in the tenant is refused naming `:unique_code`, and the create in another tenant succeeds

#### Scenario: a removed identity is caught {#verification/FR-1243/S2}
- **GIVEN** the identity's unique index dropped from the fixture's migration
- **WHEN** the derived identity test runs
- **THEN** it fails naming the identity

#### Scenario: a lossy type is caught {#verification/FR-1243/S3}
- **GIVEN** a fixture `Decimal` attribute stored in a column that truncates to two places
- **WHEN** the round-trip property runs
- **THEN** it fails and prints the shrunk value

### Requirement: `verification/FR-1244` - declared laws of order, conservation and compensation are checked as relations

A resource or flow SHALL be able to declare, in its `verification`
section, `commutes [action, ...]` (independent documents of those actions,
posted in any order, leave the same state), `conserves measure, over:
[action, ...]` (a declared sum is unchanged by those actions) and, for a
flow step with a compensation, `compensates step` (the step and its
compensation leave the state before the step). For each, the kit SHALL
derive a property over drawn sequences that compares the two sides of the
relation and prints the shrunk sequence on a failure.

#### Scenario: an order-dependent post {#verification/FR-1244/S1}
- **GIVEN** a fixture whose `post` reads a running total it does not lock and `commutes [:post]`
- **WHEN** the derived property runs
- **THEN** it fails and prints two documents and the two orders

#### Scenario: a leaking transfer {#verification/FR-1244/S2}
- **GIVEN** `conserves :quantity, over: [:transfer]` and a transfer mutant that rounds one side
- **WHEN** the derived property runs
- **THEN** it fails naming the measure and printing the shrunk transfer

#### Scenario: a compensation that leaves a trace {#verification/FR-1244/S3}
- **GIVEN** a flow step whose compensation leaves the reservation row in place and `compensates :reserve`
- **WHEN** the derived property runs
- **THEN** it fails naming the step and the leftover row

### Requirement: `verification/FR-1245` - a printed form is checked against its golden file

A resource's `verification` section SHALL accept `golden name, render:
{Module, :fun}, state: state_name, volatile: [field, ...]`, declaring a
printed form of that resource, the named state it is rendered from
(`verification/FR-007`) and its volatile fields. The kit SHALL render the
form from the state, blank its volatile fields and compare the bytes with
the committed golden file under `test/golden/`. A difference SHALL fail and
print the first differing line. `mix fix` SHALL re-record a golden file
only when the diff touches the form or its source (`testing/FR-033`).

#### Scenario: a changed total {#verification/FR-1245/S1}
- **GIVEN** a fixture invoice form and its golden file
- **WHEN** the form's total stops rounding and the kit runs
- **THEN** it fails printing the total's line from both files

#### Scenario: a volatile field {#verification/FR-1245/S2}
- **GIVEN** the form names `printed_at` volatile
- **WHEN** the form is rendered on two days
- **THEN** both renders equal the golden file

### Requirement: `verification/FR-1246` - an examples row may draw, and runs as a property

A field of an examples row SHALL accept `draw(generator)`. A row with a
drawn field SHALL run as a property under the gate's profile
(`verification/FR-019`), with the row's other fields fixed, and SHALL keep
its subject key. A failure SHALL shrink and print the row with each drawn
field replaced by its shrunk literal, ready to paste into the table.

#### Scenario: a drawn row passes {#verification/FR-1246/S1}
- **GIVEN** a row `:within_stock, [input: [qty: draw(decimal(min: 1, max: 10))]] -> :ok` on a balance of 10
- **WHEN** the table runs
- **THEN** the row runs the profile's count of draws and passes

#### Scenario: a drawn row fails and prints a literal row {#verification/FR-1246/S2}
- **GIVEN** the same row and a mutant that refuses a quantity equal to the balance
- **WHEN** the table runs
- **THEN** it fails and prints `:within_stock, [input: [qty: Decimal.new("10")]] -> :ok`

### Requirement: `verification/FR-1247` - an action declares a precondition, and a violation blames its caller

The `verification` section SHALL accept `requires action, {Module, :fun}`,
called before the action as `fun(input, record)` where `record` is the
record before the write for an update or destroy and `nil` otherwise. An
`ensures` SHALL receive the record before the write as well as the result
and the input. In dev and test, a `requires` that does not hold SHALL fail
the call before the action's changes run, and the failure SHALL name the
subject, the check and the caller's module and line. A `requires` SHALL
take the same runtime path as a flow step's `requires`
(`Lagrange.Verification.Runtime`).

#### Scenario: a precondition holds {#verification/FR-1247/S1}
- **GIVEN** `requires :post, {Checks, :period_open?}` on a fixture resource
- **WHEN** a test posts in an open period
- **THEN** the action runs and returns `:ok`

#### Scenario: a precondition fails in test {#verification/FR-1247/S2}
- **WHEN** a test posts in a closed period
- **THEN** the call raises before any change runs, naming the subject, `period_open?` and the test's module and line, and no row is written

#### Scenario: an ensures sees the record before {#verification/FR-1247/S3}
- **GIVEN** `ensures :withdraw, {Checks, :dropped_by_amount?}` comparing the balance before with the balance after
- **WHEN** a mutant withdraws twice the amount
- **THEN** the test fails naming the check

### Requirement: `verification/FR-1248` - an action's derived property holds its contract

For an action that declares `requires`, `ensures` or an invariant it can
break, the derived property (`verification/FR-016`) SHALL draw inputs from
the action's generator, keep only those its `requires` accepts, run the
action, and hold its `ensures` and every invariant whose `after` names it.
A generator from which `requires` keeps no input within the profile's
draws SHALL fail the property, naming the action and the check.

#### Scenario: the contract property catches a broken postcondition {#verification/FR-1248/S1}
- **GIVEN** an action whose `ensures` a mutant breaks for inputs above 100
- **WHEN** its derived property runs
- **THEN** it fails and prints a shrunk input of 101

#### Scenario: a precondition that admits nothing {#verification/FR-1248/S2}
- **GIVEN** `requires :post, {Checks, :never?}`
- **WHEN** the derived property runs
- **THEN** it fails naming the action and `never?`, and does not pass vacuously

#### Scenario: an invariant the action breaks {#verification/FR-1248/S3}
- **GIVEN** a declared invariant `non_negative` with `after: [:withdraw]` and a mutant that skips the balance guard
- **WHEN** the derived property of `withdraw` runs
- **THEN** it fails naming `non_negative`

### Requirement: `verification/FR-1249` - every public DSL entity and section carries an example

Each `%Spark.Dsl.Entity{}` and `%Spark.Dsl.Section{}` of a framework
package's public extension SHALL carry a non-empty `examples:`. An extension
that a DSL module without `tier: :internal` names under
`default_extensions:` is public whatever its own tier. The
checks gate SHALL fail on one that does not, naming the package, the
extension and the entity or section. The generated DSL docs SHALL show
each example under its entity.

#### Scenario: an entity without an example {#verification/FR-1249/S1}
- **GIVEN** a fixture extension with one entity and no `examples:`
- **WHEN** the checks gate runs
- **THEN** it fails naming the package, the extension and the entity

#### Scenario: an internal extension is exempt {#verification/FR-1249/S2}
- **GIVEN** the same entity in an extension marked `@moduledoc tier: :internal`
- **WHEN** the checks gate runs
- **THEN** it reports nothing for it

#### Scenario: an internal extension of a public DSL is public {#verification/FR-1249/S3}
- **GIVEN** the extension of S2 named under `default_extensions:` of a DSL module with no `tier: :internal`
- **WHEN** the checks gate runs
- **THEN** it fails naming the package, the extension and the entity

### Requirement: `verification/FR-1250` - a package's usage rules carry a part generated from its DSL docs

A package that defines a Spark extension SHALL keep, in `usage-rules.md`,
one part between generated markers, written by the cheat-sheet task from
its extensions' docs and examples. The gate SHALL fail when regenerating
the part would change it. `mix fix` SHALL regenerate it. The hand part
outside the markers SHALL be kept byte for byte.

#### Scenario: a new entity lags the rules {#verification/FR-1250/S1}
- **GIVEN** a package whose extension gains an entity with an example
- **WHEN** the gate runs before regeneration
- **THEN** it fails naming the package and the fix

#### Scenario: regeneration keeps the hand part {#verification/FR-1250/S2}
- **WHEN** `mix fix` regenerates the part
- **THEN** the generated part shows the new entity and its example, and every line outside the markers is unchanged

### Requirement: `verification/FR-1251` - doctests are for pure functions, and every declared doctest runs

A `doctest` of a module SHALL be refused when any function whose doc it
runs calls a repo, an Ash action, a process send or receive, the clock or
the file system, directly or within its module; the refusal SHALL name
the module and the call. Every module whose docs carry `iex>` examples
SHALL be named by a `doctest` in its package's suite, or listed with a
reason; the gate SHALL fail on one that is neither.

#### Scenario: a doctest of an impure function {#verification/FR-1251/S1}
- **GIVEN** a module whose documented function calls `Repo.insert!`, and a `doctest` of it
- **WHEN** the gate runs
- **THEN** it fails naming the module and `Repo.insert!`

#### Scenario: a doctest nobody runs {#verification/FR-1251/S2}
- **GIVEN** a pure module with `iex>` examples and no `doctest` of it
- **WHEN** the gate runs
- **THEN** it fails naming the module

### Requirement: `verification/FR-1252` - a product's Ash domains are boundaries

The generator and the product preset SHALL make each Ash domain of a
product a boundary that exports its domain module and the resources its
code interface admits. A call from one domain's module into another
domain's unexported module, and a relationship to an unexported resource,
SHALL be a boundary warning, which fails the commit
(`verification/FR-089`). An existing crossing SHALL be listed once as an
opt-out and counted by `verification/FR-057`.

#### Scenario: a cross-domain call {#verification/FR-1252/S1}
- **GIVEN** a fixture product with domains `Stock` and `Sales`, where `Sales` exports only its domain module
- **WHEN** a `Stock` module calls a `Sales` resource module directly
- **THEN** the compile reports a boundary warning naming both modules, and the commit fails

#### Scenario: through the code interface {#verification/FR-1252/S2}
- **WHEN** the `Stock` module calls the `Sales` domain's code interface
- **THEN** the compile reports nothing

### Requirement: `verification/FR-1253` - a rule names the check that enforces it

A rule line in a package's `usage-rules.md`, a skill under `.claude/skills/`
or an agent rules file SHALL end with `(check: NAME)`, naming a gate step,
a source rule, a Spark verifier or a Boundary rule that exists, or with
`(advisory: REASON)`. The gate SHALL fail on a check name that resolves to
nothing, and on a file whose count of rule lines with neither is above its
row in a keyed, down-only ledger (`unchecked_rules.ceiling`), whose first
rows hold today's counts. A rule line is a list item whose text holds
SHALL, MUST, never or always.

#### Scenario: a rule with no check {#verification/FR-1253/S1}
- **GIVEN** a usage rules file whose row is 0 and a new line "- Never call `Repo` from a LiveView."
- **WHEN** the gate runs
- **THEN** it fails naming the file and line

#### Scenario: a named check that does not exist {#verification/FR-1253/S2}
- **GIVEN** the same line ending `(check: no_repo_in_live)` and no check of that name
- **WHEN** the gate runs
- **THEN** it fails naming the line and `no_repo_in_live`

#### Scenario: advisory {#verification/FR-1253/S3}
- **GIVEN** the line ending `(advisory: style; no check decides it)`
- **WHEN** the gate runs
- **THEN** it reports nothing for the line

### Requirement: `verification/FR-1254` - a generated entity of a verified app passes every gate and the inventory untouched

In an app whose dependencies hold `lagrange_resource` and whose config
names a product module (`verification/FR-1233`),
`mix lagrange_gen.gen.entity` SHALL write a resource with its
`verification` section (outcomes per action), an examples companion with
one row per outcome, the domain's boundary entry, and the kit `use` its
domain needs; that entity SHALL pass `mix precommit` and
`mix lagrange_test_kit.inventory` in gate mode with no `custom` escape and
no edit. In another app it SHALL write the resource, its test and the
domain's boundary entry.

#### Scenario: a fresh entity {#verification/FR-1254/S1}
- **GIVEN** an app of the generators whose dependencies hold `lagrange_resource` and whose config names a product module
- **WHEN** `mix lagrange_gen.gen.entity Stock.Item name:string qty:decimal` runs and then `mix precommit` and the inventory in gate mode run
- **THEN** both exit 0 and the inventory lists every fact of `Stock.Item` as covered
- **AND** the same task in an app with no `lagrange_resource`, or with no product module, writes the resource with no `verification` section, its test and the domain's boundary entry, and no companion

### Requirement: `verification/FR-1381` - a change's draft takes its ids from id_next

The `specs` instruction of the `lagrange` schema and the `openspec-propose`
skill SHALL tell the author to take each new requirement id from
`mix gatehouse.openspec.id_next CAPABILITY`, and to claim an id written by
hand with `mix gatehouse.openspec.id_next --claim ID`, before writing it.

#### Scenario: the drafting text names id_next {#verification/FR-1381/S1}
- **GIVEN** the `lagrange` schema and the `openspec-propose` skill the
  package ships
- **WHEN** the `specs` instruction and the skill text are read
- **THEN** each names `mix gatehouse.openspec.id_next` and `--claim`

### Requirement: `verification/FR-1382` - one change's colliding ids move on demand

`mix gatehouse.openspec.renumber CHANGE` SHALL move each requirement id a
`draft` CHANGE adds that another change or a spec also holds to an id it
reserves for the branch through `mix gatehouse.openspec.id_next`'s
reservation, rewriting the id and its scenario ids in every file of CHANGE
and in every file the branch added or changed since its merge base with the
base branch, and printing each move. It SHALL reserve every new id before
writing any file. For a CHANGE past `draft` it SHALL fail naming its status
and `renumber-approved-ids-through-a-proposed-contract`, and write nothing.

#### Scenario: a draft's taken id moves everywhere the branch wrote it {#verification/FR-1382/S1}
- **GIVEN** a branch whose draft change adds `fixture-lane/FR-200` in its
  spec, tasks and proposed contract and in a test, while another change on
  the branch's tree adds the same id
- **WHEN** `mix gatehouse.openspec.renumber` runs for the draft
- **THEN** every one of those files names the new id where it named
  `fixture-lane/FR-200`, a longer id holding it is unchanged, the other
  change is unchanged, the new id is reserved for the branch, and the task
  prints `fixture-lane/FR-200 is now` the new id

#### Scenario: a change past draft is refused {#verification/FR-1382/S2}
- **GIVEN** the same collision with the change `approved`
- **WHEN** the task runs for it
- **THEN** it fails naming `approved` and
  `renumber-approved-ids-through-a-proposed-contract`, and no file changes

#### Scenario: nothing collides {#verification/FR-1382/S3}
- **GIVEN** a draft change whose ids no other change or spec holds
- **WHEN** the task runs for it
- **THEN** it exits 0 saying nothing collides, and no file changes

### Requirement: `verification/FR-1233` - a product's derived examples use its own tenants and actors

The derived examples of `verification/FR-013`, `FR-014`, `FR-016`, `FR-018` and `FR-059` SHALL run in a product that depends on `lagrange_resource` and not on `lagrange_engine`. A product module the product names once SHALL supply three things: a fresh tenant, an actor of a named kind in a tenant, and a tenant put into a named state. With no product module, the platform's accounts SHALL be used as today. A base example SHALL use the actor kind the product module names as its member. An actor kind or tenant state that a callback cannot build SHALL fail the suite, naming the kind and the callback.

#### Scenario: a product's own member runs the base {#verification/FR-1233/S1}
- **GIVEN** a fixture product whose tenants and users are its own resources, a product module naming `:clerk` as its member, and a resource with one create action
- **WHEN** a domain suite runs over that resource
- **THEN** the base example passes as a `:clerk` of a fresh product tenant, and the derived `another_tenant` example is refused

#### Scenario: no product module keeps the platform's accounts {#verification/FR-1233/S2}
- **GIVEN** a platform package with no product module
- **WHEN** its domain suite runs
- **THEN** every base example's actor is the platform's member, as before this change

#### Scenario: an actor kind that cannot be built fails by name {#verification/FR-1233/S3}
- **GIVEN** a product module whose actor callback raises for `:auditor`
- **WHEN** a suite that names `:auditor` runs
- **THEN** it fails naming `:auditor` and the actor callback

### Requirement: `verification/FR-1234` - every action is checked against every actor kind and tenant state, and the decisions are pinned

For each action in a domain suite, the kit SHALL derive one cell for each actor kind and tenant state the product module names. Each cell SHALL be decided by `Ash.can?`, and a real call with the base example's input SHALL agree with it: allowed means the call does not return a forbidden error, and refused means it returns a forbidden error with no row written. A cell whose `Ash.can?` and real call disagree SHALL fail, naming the cell and both answers. Each run SHALL compare every decision with a committed matrix file, one row per action, actor kind and tenant state, and SHALL fail on a cell that is missing from the file or differs from it. Writing the file SHALL be refused while a row turns from refuse to allow without a `# change:` tail. A written example for a cell SHALL replace that cell's derived example.

#### Scenario: a loosened policy fails against the pinned row {#verification/FR-1234/S1}
- **GIVEN** a matrix file whose row for `{Note, :update}`, `:viewer`, `:active` says `refuse`
- **WHEN** the update policy is changed to authorize every actor and the suite runs
- **THEN** that cell fails naming the row, the file and the new decision `allow`

#### Scenario: a check and a call that disagree fail {#verification/FR-1234/S2}
- **GIVEN** an action whose policy allows `:clerk` while its change raises a forbidden error for a clerk
- **WHEN** the suite runs
- **THEN** the cell for `:clerk` fails naming `Ash.can?` true and the call forbidden

#### Scenario: a suspended tenant's write is refused {#verification/FR-1234/S3}
- **GIVEN** a product module naming tenant states `:active` and `:suspended`, and a matrix row `refuse` for every create in `:suspended`
- **WHEN** a policy check that refuses writes in a suspended tenant is removed
- **THEN** each create's `:suspended` cell fails against its row

#### Scenario: a loosening without a change tail is not written {#verification/FR-1234/S4}
- **WHEN** the matrix is written over a row that turns from `refuse` to `allow` with no `# change:` tail
- **THEN** the write is refused, naming the row

#### Scenario: a written example replaces one cell {#verification/FR-1234/S5}
- **GIVEN** a companion example for `{Note, :archive}` as `:owner` in `:closed` expecting `:ok`
- **WHEN** the suite runs
- **THEN** that cell runs the written example, and every other cell of the action stays derived

### Requirement: `verification/FR-1235` - each accepted constraint and identity has a derived refusal, and accepted values read back

For each attribute an action accepts and each argument it takes, the kit SHALL derive one example per declared constraint: a required value left out, a string past its length, a value outside `one_of`, a value that does not `match`, and a number outside its min or max. Each SHALL start from the base example, break only that constraint, and expect the action's invalid error on that field. The error message SHALL be shown in each locale the product ships, and no row SHALL be written. A constraint the generator cannot break SHALL be reported as skipped by resource, action and field.

For each identity of a resource with a create action, the kit SHALL derive one example that creates a row and then a second row in the same tenant with the same identity values, and SHALL expect the invalid error on the identity's fields with one row left. For each create and update action, the kit SHALL derive one example that reads the written row back through the resource's primary read and SHALL expect each accepted attribute to equal its input after the attribute type's cast, except attributes the action changes after input, which the kit SHALL name in the run's summary.

#### Scenario: a dropped validation fails the derived refusal {#verification/FR-1235/S1}
- **GIVEN** an attribute `title` with `constraints max_length: 80` accepted by `:create`
- **WHEN** a change before validation truncates or replaces `title`, so that an 81-character title is accepted
- **THEN** the derived `title/max_length` example fails, naming the field and the row written

#### Scenario: the refusal is shown in each locale {#verification/FR-1235/S2}
- **GIVEN** a product shipping English and Russian, and a required `name` whose Russian message is missing
- **WHEN** the derived `name/required` example runs
- **THEN** it fails for the Russian locale, naming the msgid

#### Scenario: a constraint that cannot be broken is reported {#verification/FR-1235/S3}
- **GIVEN** an argument with a custom constraint module the generator cannot invert
- **WHEN** the suite runs
- **THEN** the run's summary lists the resource, the action and the field as skipped, and the suite does not fail on it

#### Scenario: a dropped identity fails the derived duplicate {#verification/FR-1235/S4}
- **GIVEN** an identity `unique_title` on `[:title]`
- **WHEN** the identity is no longer enforced, its unique index and its eager check removed, and the suite runs
- **THEN** the derived `unique_title/duplicate` example fails, naming the identity and the two rows written

#### Scenario: a value lost on write fails the round trip {#verification/FR-1235/S5}
- **GIVEN** `:update` accepting `title` and `note`
- **WHEN** a change in `:update` drops `note` from the changeset
- **THEN** the derived `:update/read_back` example fails, naming `note`, its input and the value read

### Requirement: `verification/FR-1236` - a derived test leaves only with its lock row

Each run of a domain suite SHALL compare the derived subject keys it holds with a committed lock file of those keys. A key in the lock that the run no longer derives SHALL fail the run, naming the key and the declaration it came from. A key the run derives that the lock lacks SHALL be added when the lock is written. A key the run no longer derives SHALL stop failing only when its row ends in a `# change:` tail naming the change that retired it; rows SHALL NOT be deleted.

#### Scenario: a removed constraint fails through the lock {#verification/FR-1236/S1}
- **GIVEN** a lock that holds the key of the derived `title/max_length` example
- **WHEN** the `max_length` constraint is deleted and the suite runs
- **THEN** it fails naming the key and the attribute `title`

#### Scenario: a new declaration joins the lock {#verification/FR-1236/S2}
- **WHEN** a new `forbid_if` policy is added and the lock is written
- **THEN** the lock holds its derived key and the run passes

### Requirement: `verification/FR-1237` - a product screen's controls answer through their actions

A screen suite over a LiveView route SHALL find each rendered control that names an action, through a selector the product names once, and map it to a resource, an action and a record. For each such control and each actor kind of the product module, the suite SHALL check four things:

- the control is shown exactly when `Ash.can?` allows the action for that actor and record;
- pressing it as an allowed actor runs that action;
- the same event sent by a refused actor is refused by the action, changes no row and shows a refusal text;
- a control drawn disabled names its reason.

A control that names no action the product declares SHALL fail the suite, naming the control.

#### Scenario: a button shown to a refused actor fails {#verification/FR-1237/S1}
- **GIVEN** a notes screen whose `archive` button is drawn for every actor, and a policy that refuses `:viewer`
- **WHEN** the screen suite runs
- **THEN** it fails for `:viewer`, naming the control and `Ash.can?` false

#### Scenario: a forged event is refused and changes nothing {#verification/FR-1237/S2}
- **GIVEN** a screen whose `archive` handler calls the action with `authorize?: false`
- **WHEN** the suite sends the `archive` event as `:viewer`
- **THEN** it fails, naming the event and the row it changed

#### Scenario: a button that runs another action fails {#verification/FR-1237/S3}
- **GIVEN** a control that names `archive` but whose handler calls `:destroy`
- **WHEN** the suite presses it as `:owner`
- **THEN** it fails, naming `archive` as declared and `:destroy` as run

### Requirement: `verification/FR-1238` - every declared state is reachable and no undeclared transition succeeds

The sequence property a resource derives (`verification/FR-018`) SHALL fail when its draws never reach a state the resource declares. The draws SHALL cover the run profile's count and an exhaustive walk of the transition table. It SHALL also fail when an action moves a row between two states that the transition table does not link. Each failure SHALL name the state or the pair.

#### Scenario: an unreachable state fails {#verification/FR-1238/S1}
- **GIVEN** a state machine declaring `:archived` with no transition into it
- **WHEN** the sequence property runs
- **THEN** it fails naming `:archived` as unreachable

#### Scenario: an undeclared move fails {#verification/FR-1238/S2}
- **GIVEN** an update action whose change sets `status` to `:posted` from `:draft`, where the table links `:draft` only to `:approved`
- **WHEN** the sequence property runs
- **THEN** it fails naming the pair `:draft` to `:posted`

### Requirement: `verification/FR-1239` - a derived suite's cost is bounded per gate

A matrix check SHALL build the tenant and actor of each kind and tenant state once and use them read-only for its `Ash.can?` checks. Each real call SHALL write only inside its own tenant. Under the precommit gate, every matrix cell SHALL be checked by `Ash.can?`, and the real call of `verification/FR-1234` SHALL run for one cell per action and decision where fewer than two dimensions of the matrix vary, else as `verification/FR-1242` says. Under the prepush gate, the real call SHALL run for every cell. Property counts SHALL come from a per-gate profile whose precommit count does not exceed its prepush count, and whose prepush count does not exceed its nightly count. Under the precommit gate, only the suites of the resources a diff touches SHALL run, and the run SHALL name the ones it skipped.

#### Scenario: precommit runs one real call per action and decision {#verification/FR-1239/S1}
- **GIVEN** an action with six actor kinds, four allowed and two refused
- **WHEN** the suite runs under precommit
- **THEN** six `Ash.can?` checks run and two real calls run, one allowed and one refused

#### Scenario: prepush runs every cell {#verification/FR-1239/S2}
- **WHEN** the same suite runs under prepush
- **THEN** six real calls run

#### Scenario: an untouched resource is skipped in precommit {#verification/FR-1239/S3}
- **GIVEN** a diff that changes only `Note`
- **WHEN** precommit runs the domain suites
- **THEN** only `Note`'s derived examples run, and the summary names the skipped resources

### Requirement: `verification/FR-1588` - another tenant's row is refused as a reference on every create and update

For every `belongs_to` of a tenant resource whose source attribute a create or update action accepts, and for every uuid argument that the product module names as a reference to a tenant resource, the kit SHALL derive one `another_tenant_reference` example per action. The example SHALL start from the base example, replace only that attribute or argument with the id of a row of the destination resource built in another tenant, and SHALL expect the action's invalid or forbidden error on that attribute or argument. It SHALL also expect no new row in either tenant and, for an update, the stored row unchanged. Each such key SHALL be written to the derived-key lock of `verification/FR-1236`, so a reference whose example is no longer derived fails the run.

#### Scenario: an unguarded reference on create fails {#verification/FR-1588/S1}
- **GIVEN** a tenant resource `Department` with `belongs_to :work_schedule` onto a tenant resource, accepted by `:create`, and no reference check
- **WHEN** the domain suite runs
- **THEN** the derived `Department.create/another_tenant_reference/work_schedule_id` example fails, naming the attribute and the row written

#### Scenario: an unguarded reference on update fails and the row is unchanged when guarded {#verification/FR-1588/S2}
- **GIVEN** the same `belongs_to` accepted by `:update`, first with a reference check and then with the check removed
- **WHEN** the suite runs each time
- **THEN** it passes with the check, the stored `work_schedule_id` unchanged, and fails without it, naming the attribute and the stored value

#### Scenario: a reference argument the product names is derived {#verification/FR-1588/S3}
- **GIVEN** a create action with a uuid argument `parent_id` that a change turns into a relation, listed by the product module as a reference to the same resource
- **WHEN** the argument's check is removed and the suite runs
- **THEN** the derived `parent_id` example fails, naming the argument

#### Scenario: a vanished reference example fails through the lock {#verification/FR-1588/S4}
- **GIVEN** a lock that holds the key of a derived `another_tenant_reference` example
- **WHEN** the product module stops listing that argument and the suite runs
- **THEN** it fails naming the key, until the row leaves the lock with a `# change:` tail

### Requirement: `verification/FR-1589` - a read runs without each argument its filter or policy reads

For each read action, the kit SHALL derive one `without_argument` example for each argument that is optional, and for each argument that a preparation, filter or policy of the action reads, as the product module lists them. The example SHALL run the read with that argument left out, through a real call and through `Ash.can?` with no arguments, in a tenant holding rows the argument would tell apart and beside another tenant's row. It SHALL fail when the read returns another tenant's row, returns a row that no value of the argument selects, or emits Ash's warning about comparing a value with `nil`, naming the action and the argument.

#### Scenario: a missing argument compared with nil fails {#verification/FR-1589/S1}
- **GIVEN** a read `:for_item` whose preparation filters `item_id == ^item_id` with no clause for a missing `item_id`
- **WHEN** the derived `without_argument` example runs through `Ash.can?` with no arguments
- **THEN** it fails naming `:for_item`, `item_id` and the `nil` comparison warning

#### Scenario: a missing optional filter that returns every row fails {#verification/FR-1589/S2}
- **GIVEN** a read with an optional `owner_id` that a policy filter reads, and a preparation that drops the filter when `owner_id` is missing
- **WHEN** the example runs with `owner_id` left out
- **THEN** it fails naming the rows returned that no `owner_id` selects

#### Scenario: a read that selects nothing without its argument passes {#verification/FR-1589/S3}
- **GIVEN** the read of S1 with a clause that filters `false` when `item_id` is missing
- **WHEN** the example runs
- **THEN** it passes with no rows and no warning

### Requirement: `verification/FR-1590` - a route a lower role may not open is refused

The routes suite of `verification/FR-060` SHALL take the product module's actor kinds and SHALL read, from the committed access matrix of `verification/FR-1234`, one row per route and actor kind saying `allow` or `refuse`. For each `refuse` row, it SHALL derive a `refused_role` visit that signs in as that kind and expects a redirect the suite lists as a refusal, or a forbidden or not-found answer. A visit that mounts SHALL fail, naming the route and the kind. A route with no row for a kind SHALL fail the suite, naming the route and the kind. A row SHALL turn from `refuse` to `allow` only under the loosening rule of `verification/FR-1234`.

#### Scenario: a lower role that mounts an administrator screen fails {#verification/FR-1590/S1}
- **GIVEN** a route `/settings/users` whose matrix row for `:cashier` says `refuse`, in a `live_session` with no role check
- **WHEN** the routes suite runs
- **THEN** the `refused_role` visit as `:cashier` fails, naming `/settings/users` and `:cashier`

#### Scenario: a refused visit that redirects passes {#verification/FR-1590/S2}
- **GIVEN** the same route with an `on_mount` role check that redirects a `:cashier` to the listed refusal path
- **WHEN** the routes suite runs
- **THEN** the visit passes

#### Scenario: a new route with no row fails {#verification/FR-1590/S3}
- **WHEN** a route is added to the router and the matrix file has no row for it
- **THEN** the suite fails naming the route and each kind without a row

### Requirement: `verification/FR-1210` - an approval refuses a proposed file it would not move

`mix gatehouse.openspec.approve` SHALL refuse, with the `Gatehouse.Refusal`
key `approve.proposed_unmoved`, a change whose folder holds a file the
approval would not move: any file under `proposed/` when
`openspec: [proposed_contract:]` is unset, and, when it is set, any file
in the proposed contract's directory other than the proposed contract and
the files under `proposed_contract_dir:` (`verification/FR-1211`). The
refusal SHALL name the change, the first such file and the setting that
would move it, and nothing SHALL be written; `--check` SHALL report the
same refusal. A change with no such file SHALL be approved as before.

#### Scenario: no setting, a proposed contract {#verification/FR-1210/S1}
- **GIVEN** a product tree whose `.gatehouse.exs` has no `openspec: [proposed_contract:]`, and a valid draft holding `proposed/contract.yaml`
- **WHEN** a person runs `mix gatehouse.openspec.approve` on it
- **THEN** it exits non-zero naming the change, `proposed/contract.yaml` and `proposed_contract:`, prints no "approved" line, and the draft's status and files are unchanged

#### Scenario: a test directory with no setting for it {#verification/FR-1210/S2}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"`, no `proposed_contract_dir:`, and a draft holding `proposed/contract.yaml` and `proposed/contract/order_test.exs`
- **WHEN** a person approves it
- **THEN** it is refused naming `proposed/contract/order_test.exs` and `proposed_contract_dir:`, and nothing is written

#### Scenario: nothing proposed {#verification/FR-1210/S3}
- **GIVEN** a tree with no `proposed_contract:` setting and a valid draft with no `proposed/` folder
- **WHEN** a person approves it
- **THEN** its status is set to approved as before

### Requirement: `verification/FR-1211` - a proposed contract's test directory moves with it

When `openspec: [proposed_contract_dir:]` names a directory relative to a
change folder, the approval SHALL move every file under it, keeping its
relative path, to the same path less the proposed contract's directory
(`proposed/contract/` becomes `contract/`), in the same write and commit
that moves the proposed contract, and SHALL remove the emptied proposed
directories. When the change holds no `contract.yaml` and the target
directory exists, the approval SHALL refuse with
`approve.contract_dir_exists`, naming it, and write nothing. When the
change holds a `contract.yaml`, a target file the proposed directory
replaces SHALL pass `verification/FR-1212`, and a target file it lacks SHALL
stay. Every refusal SHALL be decided before the first file moves.

#### Scenario: the yaml and its tests in one commit {#verification/FR-1211/S1}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"`, `proposed_contract_dir: "proposed/contract"`, and a valid draft holding both, with two test files
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --commit`
- **THEN** one commit holds `contract.yaml`, `contract/` with both files and the status, and the change has no `proposed/` folder

#### Scenario: the target exists {#verification/FR-1211/S2}
- **GIVEN** the settings of S1, and a draft holding no `contract.yaml`, a `proposed/contract/` and a `contract/` folder
- **WHEN** a person approves it
- **THEN** it is refused with `approve.contract_dir_exists` naming `contract/`, and every file is where it was

### Requirement: `verification/FR-1212` - an amendment only widens an approved contract

When a change already holds a `contract.yaml`, the approval of its
proposed contract SHALL refuse with `approve.narrows`, writing nothing,
unless the proposed contract widens the approved one: every approved
`scenarios:` entry SHALL be present with the same `id`, `test` and `app`;
every other approved top-level key SHALL be present and judged additive by
the comparator; and every approved file under `contract/` the proposed
directory replaces SHALL be judged additive by the comparator. The
comparator SHALL be the module `openspec: [contract_comparator:]` names,
implementing `Gatehouse.OpenSpec.ContractComparator`, whose callbacks
judge a top-level key's two values and a test file's two texts as
`:additive` or `{:narrower, reason}`. The default,
`Gatehouse.OpenSpec.ContractComparator.Lines`, SHALL judge equal values
additive, a list additive when it holds each approved element, a mapping
additive when it holds each approved key with an additive value,
`version:` additive when it is not smaller, and a file additive when the
approved file's lines occur in it in order. The refusal SHALL name each
dropped or changed scenario, key and file with the comparator's reason,
and its `fix:` line SHALL name `--narrow` and an SCR. `--reapprove`
SHALL accept the statuses `openspec: [reapprove_statuses:]` lists,
default `["in-progress"]`, and keep the status. The approval commit SHALL
carry `Approval-Kind: amendment` and one `Amends: <change>` trailer for
each approved change that held a `contract.yaml`.

#### Scenario: a widening amendment {#verification/FR-1212/S1}
- **GIVEN** an in-progress change whose approved contract lists one scenario and one test file, and whose proposed contract adds a scenario and appends a test to that file
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --reapprove --commit`
- **THEN** `contract.yaml` and `contract/` are the proposed ones, the status stays `in-progress`, and the commit carries `Approval-Kind: amendment` and `Amends: CHANGE`

#### Scenario: an approved scenario changes its test {#verification/FR-1212/S2}
- **GIVEN** the approved contract of S1, and a proposed contract that lists its scenario with another `test:` and drops nothing else
- **WHEN** a person re-approves the change
- **THEN** it is refused with `approve.narrows` naming the scenario id and both tests, and `contract.yaml` is unchanged

#### Scenario: a rewritten section or test file {#verification/FR-1212/S3}
- **GIVEN** an approved contract with `non_goals: [a, b]` and a test file, and a proposed contract with `non_goals: [a]` whose test file has lost a line
- **WHEN** a person re-approves the change
- **THEN** it is refused naming `non_goals` and the test file, and nothing is written

#### Scenario: a product's comparator {#verification/FR-1212/S4}
- **GIVEN** the change of S3 with only its test file reformatted, and `contract_comparator:` naming a test module that judges that file additive
- **WHEN** a person re-approves the change
- **THEN** it is approved, and with the default comparator the same tree is refused

#### Scenario: amending an implemented change {#verification/FR-1212/S5}
- **GIVEN** `reapprove_statuses: ["in-progress", "implemented"]` and an `implemented` change with a widening proposed contract
- **WHEN** a person re-approves it
- **THEN** it is approved and its status stays `implemented`, and without that setting it is refused with `approve.not_draft`

### Requirement: `verification/FR-1213` - a person narrows an approved contract by an accepted SCR

`mix gatehouse.openspec.approve CHANGE... --narrow` SHALL approve a proposed
contract that `verification/FR-1212` finds narrower only when the run is a
person's (`--by person`, `GATEHOUSE_ACTOR` unset) and the change's own
`scr/` holds an accepted SCR
(`Gatehouse.OpenSpec.Scr.accepted?/1`) whose `Covers:` lines name every
narrowed element: `contract.yaml#<scenario id>`, `contract.yaml#<key>` or
`contract/<path>`. A `contract/` file such an SCR covers and the proposed
directory lacks SHALL be removed in the same commit. It SHALL refuse
`--narrow` with `--by orchestrator` unless the setting below allows it, and
for an `agent` or `runner` actor, with `approve.narrow_actor`, and a
narrowing an accepted SCR does not cover with `approve.narrow_scr`, naming
each uncovered element. Every other rule of the approval SHALL hold. The
commit SHALL carry `Approval-Kind: narrowing` and `Amends: <change>`.

Of several changes in one call each SHALL be judged alone by these rules.
One refused SHALL refuse the call, the others with
`approve.narrow_together` naming it, and no contract SHALL be written; else
all SHALL be one commit with an `Amends:` line each.

Where the product sets `openspec: [orchestrator_narrows: [except: NAMES]]`,
`--by orchestrator` SHALL be allowed for a main session under the same
rules, and its commit SHALL also carry `Approved-By: orchestrator`. It
SHALL still be refused with `approve.narrow_actor`, naming each reason,
when the change is one an orchestrator may not approve at all (its
`blast_radius:` or `autonomy:`, a guard of `openspec/guards.txt`), when the
change or its contracts touch a capability of `deep_capabilities:` or a
capability or app of `except:`, when a covering SCR states the blast radius
`critical`, or when that SCR or a narrowed element names a field of
`tenant_fields:`. What cannot be told SHALL be the person's: a change that
names no capability or states no `blast_radius:`, a contract that cannot be
read, and a covering SCR that states no one blast radius. The setting SHALL
be absent by default. `--check` SHALL answer for any actor as the run by
that `--by` would.

#### Scenario: a covered narrowing {#verification/FR-1213/S1}
- **GIVEN** an in-progress change whose approved contract lists two scenarios with a test file each, a proposed contract that drops one scenario and its file, and an SCR with `Decision: accepted` covering both
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --narrow --reapprove --commit`
- **THEN** `contract.yaml` lacks the scenario, the test file is gone, and the commit carries `Approval-Kind: narrowing` and `Amends: CHANGE`

#### Scenario: not a person {#verification/FR-1213/S2}
- **GIVEN** the tree of S1
- **WHEN** the command runs with `--by orchestrator`, or with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused with `approve.narrow_actor` and nothing is written

#### Scenario: an uncovered narrowing {#verification/FR-1213/S3}
- **GIVEN** the tree of S1 with the SCR's `Decision:` line removed, and again with its `Covers:` naming only the scenario
- **WHEN** a person runs the command of S1
- **THEN** each is refused with `approve.narrow_scr`, the second naming only the test file, and nothing is written

#### Scenario: the orchestrator signs where the product lets it {#verification/FR-1213/S4}
- **GIVEN** a contained change whose proposed contract drops a scenario that an accepted, contained SCR covers, and `orchestrator_narrows: [except: []]`
- **WHEN** a main session runs the command of S1 with `--by orchestrator`
- **THEN** the commit carries `Approval-Kind: narrowing`, `Amends: CHANGE` and `Approved-By: orchestrator`, and `readonly` passes it for an agent; an `agent` or `runner` actor is refused with `approve.narrow_actor`

#### Scenario: what the person kept {#verification/FR-1213/S5}
- **GIVEN** the tree of S4 with, one at a time, its capability in `deep_capabilities:` or `except:`, its app in `except:`, `blast_radius: critical` or none, `autonomy: human`, a touched guard, an SCR that is critical or states no radius, and an SCR that names `tenant_id`
- **WHEN** the orchestrator runs the command
- **THEN** each is refused with `approve.narrow_actor` naming that reason, nothing is written, and a person's run approves it

#### Scenario: a rehearsal answers for the signer {#verification/FR-1213/S6}
- **GIVEN** the tree of S4 without the setting, with it, and with the app in `except:`
- **WHEN** an agent runs the command with `--by orchestrator --check`
- **THEN** it answers as the run of a main session by the orchestrator does, and writes nothing

#### Scenario: several narrowings in one call {#verification/FR-1213/S7}
- **GIVEN** two changes like the one of S4
- **WHEN** a person names both in the command of S1, and again the orchestrator where the product lets it
- **THEN** one commit holds both contracts and an `Amends:` line for each, and `readonly` passes it for an agent

#### Scenario: one refused refuses the call {#verification/FR-1213/S8}
- **GIVEN** the two changes of S7, the second with an SCR that is not accepted, and again with `blast_radius: critical` under `--by orchestrator`
- **WHEN** both are named with `--commit`, without it, and with `--check`
- **THEN** the second is refused with its own reason, the first with `approve.narrow_together`, and neither the tree nor HEAD changes

### Requirement: `verification/FR-1401` - an assertion moved into a test kit is moved

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL read
`integrity: [kits: globs]`. An assertion line that a test file of the diff
loses and a file matching those globs adds, whitespace aside, SHALL count as
moved and on neither side. A file matching those globs SHALL NOT be judged
as a test file.

#### Scenario: a support file moved into a kit {#verification/FR-1401/S1}
- **GIVEN** a test support file with one assertion line, deleted, and a kit file matching `kits:` that adds the same line, with a `lib/` change in the diff
- **WHEN** an agent's diff is judged with `kits:` set, and again without it
- **THEN** the first finds nothing, and the second names the support file with one line removed and none added

#### Scenario: a kit that drops the assertion {#verification/FR-1401/S2}
- **GIVEN** the same deletion, and a kit file that does not hold the line
- **WHEN** the agent's diff is judged with `kits:` set
- **THEN** the step blocks naming the support file, and names no kit file

### Requirement: `verification/FR-9111` - an identity example follows how the action treats the identity

For each identity of a resource and each create action, the kit SHALL derive the identity example from how that action treats the identity. When the action upserts on the identity (`upsert? true` with `upsert_identity` naming it), the kit SHALL derive `<identity>/upsert` in place of `<identity>/duplicate`: a create, then a second create with the same identity values and fresh other values, expecting the second call to succeed with the first row's primary key, exactly one row holding the identity values, and every attribute outside the action's `upsert_fields` equal to the first row's. When a key of the identity is neither accepted by the action nor the tenant attribute filled from the scope, the kit SHALL derive no example for that identity and SHALL name the identity, the action and each such key in the run's summary. When the action upserts on another identity whose keys are all keys of this identity or the tenant attribute, so that the second create meets the upsert, the kit SHALL derive no duplicate and SHALL name both identities in the summary. Any other identity SHALL keep the duplicate example of `verification/FR-1235`.

#### Scenario: an upsert keeps one row {#verification/FR-9111/S1}
- **GIVEN** a fixture resource `Code` with identity `unique_key` on `[:key]` and a create `:seed` with `upsert? true`, `upsert_identity :unique_key` and `upsert_fields [:label]`, in a suite with `derive: [:identities]`
- **WHEN** the suite runs
- **THEN** the derived `Code.seed/unique_key/upsert` example passes, and the suite holds no `Code.seed/unique_key/duplicate` key

#### Scenario: an upsert that writes a second row fails {#verification/FR-9111/S2}
- **GIVEN** the resource of S1 whose `:seed` holds a change that appends a fresh suffix to `key` before the insert
- **WHEN** the suite runs
- **THEN** `Code.seed/unique_key/upsert` fails, naming `unique_key` and the second row's primary key, which differs from the first row's

#### Scenario: a key the action does not take is reported {#verification/FR-9111/S3}
- **GIVEN** a fixture resource `Charge` with identity `unique_payment` on `[:provider, :ref]` and a create `:open` that accepts `:provider` and not `:ref`
- **WHEN** the suite runs
- **THEN** no `Charge.open/unique_payment` example is derived, the summary names `unique_payment`, `:open` and `:ref`, and no test of the suite fails

#### Scenario: an identity the upsert answers is reported {#verification/FR-9111/S4}
- **GIVEN** a fixture resource `Account` with identities `one_per_provider` on `[:tenant_id, :provider]` and `unique_customer` on `[:provider, :customer_ref]`, and a create `:ensure` that upserts on `one_per_provider`
- **WHEN** the suite runs
- **THEN** `Account.ensure/one_per_provider/upsert` is derived and passes, no `Account.ensure/unique_customer/duplicate` is derived, and the summary names `unique_customer` answered by the upsert on `one_per_provider`

### Requirement: `verification/FR-9112` - a row a derived example needs meets the database's checks

The kit SHALL build each row a derived example needs (the base example's row, its required parents and each row `given:` names) through the first builder that applies: the product module's optional `seed(resource, attributes, tenant)` for a resource the product lists under the optional `seeds/0`; else the generator the configured `generators:` namespace holds for the resource; else the seed of `Ash.Generator`. Each attribute the example sets SHALL hold the example's value whichever builder made the row. When a resource declares a database check constraint (`check_constraints` of `AshPostgres`) and neither the product nor a generator builds it, each action whose base needs such a row SHALL be named as unbuildable in the run's summary, with the resource and each constraint's name, and SHALL NOT be run.

#### Scenario: a product's seed meets the check {#verification/FR-9112/S1}
- **GIVEN** a Postgres fixture resource `Grant` with the check `left_within_bought` (`left >= 0 AND left <= bought`), an update `:draw`, and a product module that lists `Grant` under `seeds/0` and whose `seed/3` sets `left` to `bought`
- **WHEN** a domain suite runs over `Grant`
- **THEN** `Grant.draw/generated` passes and every example derived from it runs

#### Scenario: a check no builder answers is unbuildable, not failed {#verification/FR-9112/S2}
- **GIVEN** the resource of S1 and a product module with no `seeds/0`, and no generator for `Grant`
- **WHEN** the suite compiles and runs
- **THEN** the summary names `Grant.draw` as unbuildable with `left_within_bought`, no `Grant.draw` test is defined, and no test fails with the check's message

#### Scenario: the example's own value survives the product's seed {#verification/FR-9112/S3}
- **GIVEN** the product of S1 and an update `:close` of `Grant` that may start only from `state :open`
- **WHEN** the derived `Grant.close/from_closed` example runs
- **THEN** the row it acts on holds `state :closed`, and the example passes with the action's invalid error on `:state`

### Requirement: `verification/FR-9113` - a base example that fails is reported once, as the cause

When the base example of an action fails, each example derived from that base SHALL fail with a message that names the base example's key and the base's error, SHALL NOT run its own action, and SHALL NOT report an expectation of its own. The base example SHALL fail with its own error. An example derived from a base that passes SHALL run and report as before.

#### Scenario: one failing base names itself in every derived failure {#verification/FR-9113/S1}
- **GIVEN** a fixture resource `Order` whose create `:place` holds a change that raises `Ash.Error.Query.NotFound` on every call, in a suite with `derive: [:constraints, :read_back]`
- **WHEN** the suite runs
- **THEN** `Order.place/generated` fails naming `NotFound`, and `Order.place/another_tenant`, `Order.place/title/max_length` and `Order.place/read_back` each fail with a message that names `Order.place/generated` and `NotFound` and does not say "expected the invalid error"

#### Scenario: a derived example of a passing base keeps its own failure {#verification/FR-9113/S2}
- **GIVEN** the resource of S1 with the raising change replaced by one that truncates `title` to 80 characters
- **WHEN** the suite runs
- **THEN** `Order.place/generated` passes and `Order.place/title/max_length` fails with its own message naming `title` and the row written

### Requirement: `verification/FR-9114` - a product module is checked when its suite compiles

A derived suite that takes `product:` SHALL check, when it compiles, that the module is loaded, declares `@behaviour Lagrange.Examples.Product` and exports each required callback of that behaviour. Otherwise the compile SHALL fail with an error naming the module and either the missing behaviour or each missing callback. The same check SHALL apply to the module the config names when the suite names none. A module that passes the check SHALL compile and run as before.

#### Scenario: a missing callback fails the compile {#verification/FR-9114/S1}
- **GIVEN** a fixture module `HalfProduct` that declares `@behaviour Lagrange.Examples.Product` and defines every required callback except `tenant_states/0`
- **WHEN** a domain suite with `product: HalfProduct` is compiled
- **THEN** the compile fails with an error naming `HalfProduct` and `tenant_states/0`, and no companion test module is defined

#### Scenario: a module without the behaviour fails the compile {#verification/FR-9114/S2}
- **GIVEN** a fixture module `LooseProduct` that defines every callback and declares no behaviour
- **WHEN** a domain suite with `product: LooseProduct` is compiled
- **THEN** the compile fails with an error naming `LooseProduct` and `@behaviour Lagrange.Examples.Product`

#### Scenario: the configured module is checked too {#verification/FR-9114/S3}
- **GIVEN** `config :lagrange_resource, examples_product: HalfProduct` and a domain suite with no `product:`
- **WHEN** the suite is compiled
- **THEN** the compile fails naming `HalfProduct` and `tenant_states/0`

### Requirement: `verification/FR-9115` - only a constraint that can refuse a value is a refusal candidate

The kit SHALL treat as a refusal candidate only a constraint that can refuse a value. For the types Ash defines, the kit SHALL hold, as data, the constraints that only cast, trim, shape or store a value (`allow_empty?`, `trim?`, `precision`, `scale`, `storage_type`, `cast_dates_as`, `timezone`, `storage`, `remove_nil_items?`, `empty_values`, `unsafe_to_atom?`), and SHALL neither derive an example for them nor name them in the summary. Every other constraint, including each constraint of a type the product defines, SHALL be broken by a derived example or named in the summary as one the generator cannot break, as `verification/FR-1235` says.

#### Scenario: a casting constraint adds no summary entry {#verification/FR-9115/S1}
- **GIVEN** a fixture create that accepts `due_at`, a `:utc_datetime_usec` attribute with `cast_dates_as:` and `timezone:` set, in a suite with `derive: [:constraints]`
- **WHEN** the suite runs
- **THEN** the summary holds no entry for `due_at`, and the suite derives no `due_at` refusal

#### Scenario: a value constraint of an Ash type is still reported {#verification/FR-9115/S2}
- **GIVEN** the create of S1 also accepting `tags`, a `{:array, :string}` attribute with `nil_items?: false`
- **WHEN** the suite runs
- **THEN** the summary names `tags` and `nil_items?` as a constraint the generator cannot break

### Requirement: `verification/FR-9116` - the member-refused check runs in the product's scope

The compile-time check of `verification/FR-1233` that a member is refused before any data is read SHALL ask `Ash.can?` with the scope the product module's `scope/2` returns for the probe tenant and the member, and SHALL use `%Lagrange.Scope{}` only when the product defines no `scope/2`. An action SHALL be named in the summary as refused to a member only when that check answers false.

#### Scenario: a policy that reads the product's scope admits the member {#verification/FR-9116/S1}
- **GIVEN** a fixture product whose `scope/2` returns a scope carrying the member's desk in its shared context, and a resource whose create policy authorizes only an actor whose shared context carries a desk
- **WHEN** a domain suite over that resource compiles and runs
- **THEN** the summary does not name the create as refused to a member, and its base example passes

#### Scenario: a policy that refuses every actor is still named {#verification/FR-9116/S2}
- **GIVEN** the product of S1 and a second create whose policy forbids every actor
- **WHEN** the suite compiles
- **THEN** the summary names that create as refused to a member

### Requirement: `verification/FR-9117` - the another-tenant example runs as an actor that tenant policies bind

A product module MAY name, with the optional callback `crosses_tenants/0`, the actor kinds its policies let act in any tenant. The derived `another_tenant` example SHALL run as the member kind of another tenant when `crosses_tenants/0` does not name the member kind; otherwise it SHALL run as the first kind of `actor_kinds/0` that is neither named there nor `:anonymous`, and its key SHALL stay `another_tenant`. When every kind is named there, the kit SHALL derive no `another_tenant` example and SHALL name each action in the summary with the reason that every actor kind crosses tenants. A product with no `crosses_tenants/0` SHALL get the example as before.

#### Scenario: a crossing member hands the example to a bound kind {#verification/FR-9117/S1}
- **GIVEN** a fixture product with `member/0` `:admin`, `actor_kinds/0` `[:admin, :clerk]` and `crosses_tenants/0` `[:admin]`, and a resource whose policies bypass for `:admin` and authorize a clerk only in the clerk's own tenant
- **WHEN** a domain suite runs over its create
- **THEN** the create's base example runs as `:admin` and passes, and its `another_tenant` example runs as a clerk of another tenant and passes, refused

#### Scenario: the bound kind still catches a missing tenant check {#verification/FR-9117/S2}
- **GIVEN** the product and resource of S1 with the clerk's own-tenant check removed from the create policy
- **WHEN** the suite runs
- **THEN** the create's `another_tenant` example fails, naming the row written in the other tenant

#### Scenario: no bound kind is reported {#verification/FR-9117/S3}
- **GIVEN** the product of S1 with `crosses_tenants/0` `[:admin, :clerk]`
- **WHEN** the suite runs
- **THEN** no `another_tenant` example is derived, and the summary names each action of the resource with the reason that every actor kind crosses tenants

### Requirement: `verification/FR-1423` - a task text changed by a person's commit for that change passes the ledger

`task_ledger` (`verification/FR-1004`) SHALL accept a changed task text when
the last commit in the range from the base to `HEAD` that touched the change's
`tasks.md` is not a merge, carries the full person trailer set of
`verification/FR-1302` (`Approved-By: person`, `Approval-Rule: by-name` and a
non-empty `Person:`) and a `Change:` trailer naming that change, and the task's text in the working tree
equals its text in that commit. It SHALL still report a lost task, a tick
without its lines, and a text that differs from that commit. The accepted
commit SHALL be named once on the step's pass line.

#### Scenario: a person's rewrite on a lane {#verification/FR-1423/S1}
- **GIVEN** a lane whose last commit on `openspec/changes/C/tasks.md` rewrites task 2.2, with trailers `Approved-By: person`, `Approval-Rule: by-name`, `Person: P` and `Change: C`, and an agent actor
- **WHEN** `task_ledger` runs
- **THEN** it passes and its line names that commit

#### Scenario: the agent edits the text again {#verification/FR-1423/S2}
- **GIVEN** the lane of S1 and a later agent commit with no such trailers that changes the text of task 2.2 again
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 and blocks

#### Scenario: the trailers name another change {#verification/FR-1423/S3}
- **GIVEN** a commit with the full person trailer set and `Change: D` that rewrites task 2.2 of change C
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 of C

#### Scenario: a person's commit that loses a task {#verification/FR-1423/S4}
- **GIVEN** a commit with the full person trailer set and `Change: C` that deletes task 2.3 of C
- **WHEN** `task_ledger` runs
- **THEN** it reports that C lost task 2.3

#### Scenario: an uncommitted edit after the person's commit {#verification/FR-1423/S5}
- **GIVEN** the lane of S1 and a working tree whose task 2.2 differs from the person's commit
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2

#### Scenario: a commit with only Approved-By and Change is an agent edit {#verification/FR-1423/S6}
- **GIVEN** a commit that rewrites task 2.2 of C with `Approved-By: person` and `Change: C` and no `Approval-Rule` or `Person:` trailer, and an agent actor
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 and blocks, as for an agent edit

### Requirement: `verification/FR-1304` - a design answers the forward review

The required headings of a schema SHALL be the `###` headings under `## Forward review` in its `templates/design.md` whose prompt comment does not begin `Optional`. For each change created on or after this requirement's archive date, `mix openspec.check` SHALL fail a `design.md` that lacks a required heading of the change's schema under `## Forward review`, or holds one whose body, HTML comments removed, is empty or is `n/a:` with no reason after it, naming the change and each heading. A change with tasks and no `design.md` SHALL fail the same way, and a change whose schema's template has no `## Forward review` SHALL pass. The `Options` heading's body SHALL begin `One-way door:` or `Two-way door:` followed by a reason, else it fails the same way. The check SHALL judge only that each heading is present and answered, never what an answer says.

#### Scenario: a missing heading fails {#verification/FR-1304/S1}
- **GIVEN** a new change whose design's Forward review holds every required heading but `Recursion and re-entry`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change and `Recursion and re-entry`

#### Scenario: an n/a with no reason fails, one with a reason passes {#verification/FR-1304/S2}
- **GIVEN** two new changes whose designs answer `Security and tenancy` with `n/a:` and with `n/a: reads only files the repository tracks`, every other required heading answered
- **WHEN** `mix openspec.check` runs
- **THEN** it fails for the first change only, naming `Security and tenancy`

#### Scenario: an older change is not read {#verification/FR-1304/S3}
- **GIVEN** a change created the day before this requirement's archive date whose design has no Forward review
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for that change

#### Scenario: the optional heading may be left out {#verification/FR-1304/S4}
- **GIVEN** a new change whose design answers every required heading and has no `Grounding` heading
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for that change

#### Scenario: the Options heading opens with its door {#verification/FR-1304/S5}
- **GIVEN** two new changes, every other required heading answered, whose `Options` bodies are `Two-way door: one template line, reverted by one commit` and `We weighed three options`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails for the second change only, naming `Options`

### Requirement: `verification/FR-1305` - a change's citations are checked at commit

`mix precommit` SHALL run the citations check of `verification/FR-1018` and the forward review check of `verification/FR-1304` whenever the diff it judges holds a `proposal.md` or `design.md` of an open change, and SHALL skip both when it holds neither. It SHALL refuse only a finding of a change whose files the diff touches, by the rule of `verification/FR-9200`. When the diff cannot be read, every finding SHALL count.

#### Scenario: a broken citation fails the commit gate {#verification/FR-1305/S1}
- **GIVEN** a staged new change whose `design.md` cites a line past the end of a tracked file
- **WHEN** `mix precommit` runs
- **THEN** it fails at the citations step naming the citation

#### Scenario: a diff with no change documents skips both {#verification/FR-1305/S2}
- **GIVEN** a staged edit to one package source file only
- **WHEN** `mix precommit` runs
- **THEN** neither the citations check nor the forward review check runs

#### Scenario: another change's broken citation refuses nothing {#verification/FR-1305/S3}
- **GIVEN** a change on the base whose proposal cites a line past the end of a file, and a staged proposal of a second change with no finding
- **WHEN** `mix precommit` runs
- **THEN** the step passes, and when the diff cannot be read it fails naming the first change

### Requirement: `verification/FR-1306` - open work related to a topic is listed by its words

`mix gatehouse.openspec.related WORDS` SHALL print at most 10 entries, highest score first, ranked by the overlap of WORDS with each open change's name and `## Why` and with each living requirement's heading and body, each term weighted by its inverse document frequency over those entries. Each line SHALL give the score, the kind (`change` with its status, or `requirement`), the change name or requirement id, and its title or first Why line. Archived changes SHALL NOT be listed, an entry sharing no term with WORDS SHALL NOT be listed, and no WORDS SHALL be a usage error. It SHALL write nothing.

#### Scenario: a change and a requirement on the topic are listed with their ids {#verification/FR-1306/S1}
- **GIVEN** a fixture tree with an open draft `warm-the-slot-pool` whose Why speaks of warm slots, a living requirement `coding-loop/FR-447` on the warm slot pool, and an archived change on warm slots
- **WHEN** `mix gatehouse.openspec.related "warm slot pool"` runs
- **THEN** it prints `warm-the-slot-pool` with status `draft` and `coding-loop/FR-447`, and not the archived change

#### Scenario: a rare term outranks a common one {#verification/FR-1306/S2}
- **GIVEN** a fixture tree where `gate` appears in every entry and `tenancy` in one change only
- **WHEN** `mix gatehouse.openspec.related "gate tenancy"` runs
- **THEN** the change holding `tenancy` is listed first

#### Scenario: at most ten entries, and none for no words {#verification/FR-1306/S3}
- **GIVEN** a fixture tree with 15 open changes that each share a term with the words
- **WHEN** `mix gatehouse.openspec.related` runs with those words, and again with no words
- **THEN** the first run prints 10 entries, and the second exits non-zero with its usage line

### Requirement: `verification/FR-999` — a product's requirement ids and test tags are read as written

The OpenSpec checks SHALL read a requirement id at the start of a
requirement heading's title with or without backticks, and the test reader
SHALL take test keys from the tags `tests: [key_tags:]` names. Without the
setting, the test reader SHALL read as before.

#### Scenario: a bare id is a requirement {#verification/FR-999/S1}
- **WHEN** a spec holds `### Requirement: orders/FR-001 Title` and a second spec claims `orders/FR-001`
- **THEN** `Gatehouse.OpenSpec.Ids` reports the id claimed twice

#### Scenario: a named tag keys a test {#verification/FR-999/S3}
- **WHEN** `key_tags: [:criterion]` is set and a test holds `@tag criterion: "orders/FR-001/S1"`
- **THEN** `ScenarioLinks` counts that scenario as linked

### Requirement: `verification/FR-1000` — the schema link keeps a product's schemas

`mix gatehouse.openspec.schemas` SHALL NOT delete or replace a directory at
`openspec/schemas`. When that path is a directory, it SHALL link each
shipped schema the directory does not hold at `openspec/schemas/<name>`.

#### Scenario: a product schema stays {#verification/FR-1000/S1}
- **WHEN** `openspec/schemas/` is a directory holding a product schema `openspec/schemas/product/`, and `mix gatehouse.openspec.check` runs
- **THEN** `openspec/schemas/product/` is unchanged, the shipped schemas are linked beside it, and the checks run

### Requirement: `verification/FR-1001` — a check that read nothing is not green

A check that read no input from the tree or docs it was configured for
SHALL report `warned`, naming what it read none of. `Gatehouse.DocRules`
SHALL find rule paragraphs by the `docs: [rule_words:]` pattern when set.

#### Scenario: no requirement read {#verification/FR-1001/S1}
- **WHEN** `Gatehouse.OpenSpec.Ids` runs over a tree where it reads no requirement id
- **THEN** the step is `warned` and says it read 0 requirements

#### Scenario: rule words in another language {#verification/FR-1001/S2}
- **WHEN** `rule_words` matches a non-English word for "must not" (the Russian word, written in Cyrillic in the doc) and a configured doc holds a paragraph in that language using it, with no `(check: ...)`
- **THEN** `DocRules` reports it as a rule paragraph with neither `(check: ...)` nor `(unenforced)`

### Requirement: `verification/FR-1024` — change metadata is read with a YAML parser and written one key in place

`Gatehouse.OpenSpec.Metadata` SHALL read a change's `.openspec.yaml` with
a YAML parser and return each key, including `depends_on` as a list.
Setting one key SHALL write that key and leave every other line of the
file byte for byte unchanged. `openspec: [proposed_contract:]`
SHALL name the path, relative to a change folder, where a draft keeps its
contract before approval; unset, a draft has none.

#### Scenario: one key written in place {#verification/FR-1024/S1}
- **GIVEN** a file holding a comment line, `status: draft` and `depends_on: ["12"]`
- **WHEN** the status is set to approved
- **THEN** the file holds `status: approved`, and the comment and `depends_on` line are unchanged

#### Scenario: a list read {#verification/FR-1024/S2}
- **WHEN** a file holds `depends_on:` as a block list over two lines
- **THEN** the reader returns both names

### Requirement: `verification/FR-1142` - a ticked task needs an approved contract

`mix openspec.check` SHALL fail for a change that is not
`skip_specs: true`, has a task ticked in its `tasks.md` and holds no
`contract.yaml`. Each finding SHALL name the change, the first ticked task
and its line, the count of ticked tasks and, when a proposed contract waits,
the approve task that moves it into place, with `--reapprove` when the
change is `in-progress`. A change that holds a `contract.yaml` SHALL pass
whatever its status, and so SHALL a change with no ticked task and a
change that sets `skip_specs: true`.

#### Scenario: ticked over a proposal {#verification/FR-1142/S1}
- **GIVEN** a change with two ticked tasks, a `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change, the first ticked task and its line, and the approve task that moves the proposed contract, with `--reapprove` for an `in-progress` change

#### Scenario: an approved contract {#verification/FR-1142/S2}
- **GIVEN** a change with ticked tasks and a `contract.yaml`, at any status
- **WHEN** the check runs
- **THEN** it reports nothing for that change

#### Scenario: nothing ticked, or no behavior {#verification/FR-1142/S3}
- **GIVEN** a change with no ticked task and no contract, and a `skip_specs: true` change with ticked tasks and no contract
- **WHEN** the check runs
- **THEN** it reports neither

### Requirement: `verification/FR-9137` - an instruction commits only what it covers

`mix gatehouse.instruct` SHALL refuse, and commit nothing, when a staged
path matches no `--covers` glob. It SHALL also refuse when a `--covers`
glob matches `openspec/changes/*/contract.yaml` or a path under
`openspec/specs/`, and name `mix gatehouse.openspec.approve CHANGE
--commit`. An empty index SHALL stay allowed.

#### Scenario: a staged path outside the covers is refused {#verification/FR-9137/S1}
- **GIVEN** a listed person with `test/a_test.exs` and `openspec/changes/x/contract.yaml` staged
- **WHEN** they run `mix gatehouse.instruct --covers test/** --words "rewrite ok"`
- **THEN** it exits non-zero naming `openspec/changes/x/contract.yaml`, and HEAD does not move

#### Scenario: covers over an approval path are refused {#verification/FR-9137/S2}
- **GIVEN** a listed person with nothing staged
- **WHEN** they run `mix gatehouse.instruct --covers openspec/** --words "ok"`
- **THEN** it exits non-zero, names `mix gatehouse.openspec.approve CHANGE --commit`, and HEAD does not move

### Requirement: `verification/FR-9138` - a person commit is its listed author's

`Gatehouse.Base.instruction/3` and `Gatehouse.Base.person_commit/3`
SHALL count a commit only when the email of its `Person:` trailer is the
commit's author email and is listed in `persons:` of `.gatehouse.exs` at
the base.

#### Scenario: trailers by another author do not count {#verification/FR-9138/S1}
- **GIVEN** a branch commit authored by `agent@example.com` carrying `Approved-By: person`, `Approval-Rule: instruction`, `Person: Ana <ana@example.com>` and `Covers: test/**`, with `ana@example.com` listed
- **WHEN** `Base.instruction/3` is asked about `test/a_test.exs`
- **THEN** it answers `nil`

#### Scenario: an unlisted author does not count {#verification/FR-9138/S2}
- **GIVEN** a by-name approval commit authored and named by `bo@example.com`, who is not in `persons:` at the base
- **WHEN** `Base.person_commit/3` is asked about the change's `.openspec.yaml`
- **THEN** it answers `nil`

### Requirement: `verification/FR-9139` - a person commit opens only what its rule names

`Gatehouse.Ceilings.by_person/3` SHALL count a person commit for a path
only under that commit's own rule:

- an instruction, when a `Covers:` glob matches the path;
- a by-name approval, when the path lies under an
  `openspec/changes/<name>/` directory the commit changes;
- a ceiling raise, when the path is the ceiling file the commit changes.

A person commit with none of these rules SHALL open nothing.

#### Scenario: an instruction does not open what it does not cover {#verification/FR-9139/S1}
- **GIVEN** `readonly` over `ops/**/*.ceiling` and a listed person's instruction commit with `Covers: test/**` that also changes `ops/x.ceiling`
- **WHEN** `readonly` runs for the agent
- **THEN** it refuses `ops/x.ceiling`

#### Scenario: an approval opens its own change {#verification/FR-9139/S2}
- **GIVEN** a listed person's by-name approval commit that moves `openspec/changes/x/proposed/contract.yaml` to `openspec/changes/x/contract.yaml`
- **WHEN** `readonly` runs for the agent
- **THEN** `openspec/changes/x/contract.yaml` passes

### Requirement: `verification/FR-9140` - a hand-written approval trailer is refused

The commit-msg step SHALL refuse a message with a line starting
`Approved-By:`, and its fix SHALL name `mix gatehouse.openspec.approve
CHANGE --commit`, `mix gatehouse.instruct` and `mix
gatehouse.ceiling.raise`.

#### Scenario: an agent's commit with the trailer is refused {#verification/FR-9140/S1}
- **GIVEN** a commit message "Fix x\n\nApproved-By: person\nPerson: Ana <ana@example.com>"
- **WHEN** the commit-msg step checks it
- **THEN** it reports `approved_by_by_hand` and its fix names the three tasks

### Requirement: `verification/FR-9128` - an approval commit opens its contract

The `readonly` step SHALL pass a change's `contract.yaml` when every
commit between the base's fork point and `HEAD` that changes it carries
`Approved-By: person` or `Approved-By: orchestrator`, a non-empty
`Approval-Rule:`, and a `Person:` whose email equals the commit's author
email and, when `persons:` is set, is listed there; when each such commit
changes only files under the changes root; and when the working tree
leaves the file as committed. Every other change to an approved change's
`contract.yaml` SHALL be judged as before. The step's refusal SHALL name
`mix gatehouse.openspec.approve CHANGE --commit` as the way an approved
contract changes.

#### Scenario: a person's approval commit passes {#verification/FR-9128/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml`, and a branch whose one commit approves the change `x` with `Approved-By: person`, `Approval-Rule: by-name` and the author as `Person:`
- **WHEN** the `readonly` step runs for an agent
- **THEN** it finds nothing for `openspec/changes/x/contract.yaml`

#### Scenario: a later edit of the approved contract {#verification/FR-9128/S2}
- **GIVEN** the branch of S1 and a later commit without the trailers that changes the same `contract.yaml`
- **WHEN** the `readonly` step runs for an agent
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: a Person who is not the author {#verification/FR-9128/S3}
- **GIVEN** an approval commit whose `Person:` email differs from its author's
- **WHEN** the `readonly` step runs for an agent
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: the refusal names the approve task {#verification/FR-9128/S4}
- **GIVEN** the `:readonly` step
- **WHEN** its fix line is read
- **THEN** it names `mix gatehouse.openspec.approve CHANGE --commit`

### Requirement: `verification/FR-9123` - an unmet dependency holds only the tasks that touch what it writes

An unmet `depends_on` dependency (`verification/FR-1293`) SHALL hold an open numbered task of the dependent only when the task names the dependency's id, an anchor of it, a path or a module in backticks that an open task of the dependency names, or a path in a directory one of them names (or the other way round), or when either side's write set is unknown: the task names no path, an open task of the dependency names no path, or the dependency has no open task. Every other open task SHALL be free. The roadmap SHALL give each change its held tasks with the dependencies holding each, and its free tasks. A change SHALL count as waiting on an unmet dependency (`verification/FR-1295`) only when it has an unmet dependency and no free task, and `--chains` SHALL print the unmet edges, how many of them hold a task, and the held tasks out of the open tasks of the changes with an unmet dependency.

#### Scenario: a task that touches nothing the dependency writes is free {#verification/FR-9123/S1}
- **GIVEN** change A with an open task adding `App.Ledger.post/2` in `lib/a/post.ex`, and B depending on A with tasks editing `lib/b/form.ex`, calling from `lib/a/post.ex`, using `App.Ledger.post/2`, wiring `lib/a/`, naming no path, and citing change A
- **WHEN** the roadmap is built
- **THEN** B's free task is 1.1 alone, 1.2 to 1.6 are held by A, and the readiness of 1.2 names A, which has not landed

#### Scenario: an unknown write set holds {#verification/FR-9123/S2}
- **GIVEN** change C whose open task names no path, and D depending on C with a task editing `lib/d/x.ex`
- **WHEN** the roadmap is built
- **THEN** D has no free task and its task 1.1 is held by C

#### Scenario: a change with a free task is not counted waiting {#verification/FR-9123/S3}
- **GIVEN** a chain of ten changes in which every third change's only task extends its predecessor's file and every other change has a task on a file of its own
- **WHEN** the chain figures are built
- **THEN** 9 of the 11 open changes have an unmet edge, 3 are waiting (27%), 3 edges hold a task, and 3 of 15 tasks are held

### Requirement: `verification/FR-1419` - every landed task counts toward its stream's delivery rate

`mix gatehouse.openspec.rate` SHALL read the base's first-parent history
over the last `--days` days, 28 by default, and count each `Change:` and
`Task:` pair once, whatever wrote the commit, less the pairs a revert in
the window takes back. It SHALL attribute each pair to the `stream:` of its
change, read from the archive for an archived change, and to `none` when
the change has none. Per repository and per stream it SHALL print the tasks
landed in each week of the window, the median and the 20th-percentile
weekly count, the median number of changes landing a task on the same
day, the open tasks of approved and in-progress changes, the share of
counted pairs a loop turn names, and the number of commits that tick a
task with no trailer. A stream with fewer than 10 counted tasks SHALL be
marked `thin`. `--json` SHALL print the same figures as one object.

#### Scenario: lane and loop ticks count alike {#verification/FR-1419/S1}
- **GIVEN** a repository whose base holds, in the last 28 days, three lane commits ticking tasks of change `a` (stream `gates`), two loop commits ticking tasks of `a`, and one commit ticking a task of `b` (stream `loop`)
- **WHEN** `mix gatehouse.openspec.rate --json` runs
- **THEN** stream `gates` counts 5 tasks and stream `loop` 1, and the share named by a loop turn reads 2 of 5 for `gates`

#### Scenario: an archived change keeps its stream {#verification/FR-1419/S2}
- **GIVEN** change `c` of stream `runtime` archived after two of its tasks landed in the window
- **WHEN** the rate runs
- **THEN** stream `runtime` counts the 2 tasks

#### Scenario: a thin stream and a reverted tick {#verification/FR-1419/S3}
- **GIVEN** stream `accounts` with 4 landed tasks in the window, one of them reverted later in the window
- **WHEN** the rate runs
- **THEN** `accounts` counts 3 tasks and is marked `thin`

### Requirement: `verification/FR-9201` - the readonly step passes a regenerated Ash section

The `readonly` step SHALL pass, for every actor, a read-only
`<root>/specs/<capability>/contract.md` whose working-tree content outside its
first `ash-derived` region equals the base's, both holding the region, and
whose whole content equals what `Gatehouse.OpenSpec.AshSync` renders there
from the tree's Ash domains, recomputed by the step. Every other change to the
file SHALL stay a finding, and a file the step cannot judge SHALL stay a
finding.

#### Scenario: a regenerated Ash section passes {#verification/FR-9201/S1}
- **GIVEN** `readonly:` holding `openspec/specs/**` and a base whose `contract.md` region of `sales-orders` is stale
- **WHEN** an agent's diff is what `mix gatehouse.openspec.ash_sync` writes and the step runs
- **THEN** it passes

#### Scenario: a line outside the region is refused {#verification/FR-9201/S2}
- **GIVEN** the base of S1
- **WHEN** the diff regenerates the region and also changes a hand-written line of the file
- **THEN** the step blocks naming the file

#### Scenario: a hand-edited region is refused {#verification/FR-9201/S3}
- **GIVEN** a base whose region is current
- **WHEN** the diff changes a line inside the region to text the sync does not render
- **THEN** the step blocks naming the file

### Requirement: `verification/FR-9169` - justify an agent budget by its effect

An agent budget SHALL identify its scope, unit, measurement and reason for the boundary. A historical size alone warrants advice. Blocking needs evidence of harm or a documented resource constraint and a check on a valid neighbour. Keep independent correctness checks effective. Review the budget when the workload or delivery mechanism changes.

#### Scenario: Description length is advisory {#verification/FR-9169/S1}
- **WHEN** model-invoked skill descriptions total 561 words against the 560 word reference
- **THEN** the finding gives the count and reference and does not fail the check

#### Scenario: Routing remains enforceable {#verification/FR-9169/S2}
- **WHEN** a user-invoked skill cannot be found through the configured router and the word reference is exceeded
- **THEN** the routing defect still blocks and the size finding remains advisory

#### Scenario: Independent repair survives {#verification/FR-9169/S3}
- **WHEN** many occurrences of one defect precede a different defect in a bounded repair prompt
- **THEN** both causes are visible before extra occurrences, with the available fix and a pointer to omitted details when a log is available

### Requirement: `verification/FR-10634` - a dependency the person defers by scope does not hold its dependent

A change's `.openspec.yaml` MAY set `hold_kind:` beside `hold:`. A hold SHALL be a scope deferral when `hold_by:` is `person` or absent and `hold_kind:` is `scope`, or, with no `hold_kind:`, when `hold:` contains "deferred to v", "not needed for release", "отложено владельцем" or "не нужно для релиза", case aside. The roadmap SHALL leave a dependency that is not met (`verification/FR-1293`) on a change under a scope deferral out of the dependent's unmet dependencies, so it decides neither the dependent's state nor its wave, and SHALL give it in the row's `starts_without` with the hold text and in the waiting reasons as "is deferred by the owner, HOLD". The dependent's open tasks whose text names the deferred change as a whole word SHALL stay held by it (`verification/FR-9123`). Any other hold SHALL leave the dependency rule as it is, and `rule: :archived` SHALL read every open dependency as unmet.

#### Scenario: a scope deferral does not hold its dependent {#verification/FR-10634/S1}
- **GIVEN** approved `goldens` with an open task and `hold: 1C parity goldens, deferred to v3 by the owner`, and approved `reports` depending on it with task 1.1 naming `lib/report.ex` and task 1.2 marked `{after: goldens}`
- **WHEN** the roadmap is built and the readiness check reads `reports`
- **THEN** `reports` is startable in wave 0, `starts_without` gives `goldens` with the hold, 1.2 is held by `goldens` with the reason "is deferred by the owner, ..." and 1.1 is free, and no dependency finding names `reports`

#### Scenario: a hold that is not a scope deferral keeps holding {#verification/FR-10634/S2}
- **GIVEN** the tree of S1 with the hold "the build is broken", or "deferred to v3" with `hold_kind: fault`, or "deferred to v3" with `hold_by: orchestrator`
- **WHEN** the roadmap is built
- **THEN** `reports` waits on `goldens` and its `starts_without` is empty

### Requirement: `verification/FR-1403` - a derived example does not collide with its base's rows

A derived example of `verification/FR-013` and `verification/FR-014` SHALL seed each of its `given` rows with identity values unique to the example, except an identity attribute its derived change sets, so that an identity the resource checks eagerly refuses neither the base nor the example.

#### Scenario: an eager identity does not break a derived example {#verification/FR-1403/S1}
- **GIVEN** a resource with `identity :unique_title, [:title], eager_check?: true` and an update action
- **WHEN** its `generated` and `missing_row` examples run in one test
- **THEN** both pass, and `missing_row` answers `:not_found`

#### Scenario: a derived change keeps the identity value it sets {#verification/FR-1403/S2}
- **GIVEN** a derived example whose change sets the identity attribute
- **WHEN** it runs
- **THEN** its row holds the value the change set

### Requirement: `verification/FR-9189` - Cyrillic in code warns and refuses nothing

With `text: [cyrillic: [code: :warn]]` in `.gatehouse.exs`, the `text` step SHALL name each file under `lib/`, `test/`, `config/`, `packages/*/lib/` or `packages/*/test/` holding Cyrillic, with its first line, as an advisory finding that fails no step; it SHALL judge no other file.

#### Scenario: code warns, specs and docs are not judged {#verification/FR-9189/S1}
- **GIVEN** `text: [cyrillic: [code: :warn]]` and Cyrillic in `lib/a.ex`, `packages/p/test/b_test.exs`, `docs/guide.md`, an OpenSpec spec and a priv text file
- **WHEN** the `text` step runs
- **THEN** it names `lib/a.ex:1` and `packages/p/test/b_test.exs:2` as advisory findings and no other file, and no finding blocks

### Requirement: `verification/FR-9190` - a commit message is judged only where the product forbids Cyrillic

`Gatehouse.MessageCheck` SHALL judge the messages of a range and a message text for Cyrillic only when the checkout's `.gatehouse.exs` sets `text: [cyrillic: :forbid]`; it SHALL refuse an `Approved-By:` line in a message text under any setting. Land, approve and the land queue SHALL pass their checkout to it. The mirror's `pre-receive` SHALL not judge a ref whose pushed tip sets `cyrillic:` to `:allow` or to a scoped list.

#### Scenario: no message is judged without forbid {#verification/FR-9190/S1}
- **GIVEN** a checkout with `text: [cyrillic: [code: :warn]]`, then one with `text: [cyrillic: :allow]`, and a commit whose message holds Cyrillic
- **WHEN** the range and a Cyrillic message text are judged
- **THEN** both pass, and a message text with an `Approved-By:` line is refused

#### Scenario: the mirror passes a tip that scopes the check {#verification/FR-9190/S2}
- **GIVEN** a mirror with the msgcheck hook and a pushed tip whose `.gatehouse.exs` holds `text: [cyrillic: [code: :warn]]`
- **WHEN** commits whose messages hold Cyrillic are pushed
- **THEN** the push is accepted

### Requirement: `verification/FR-9191` - the friction report lists each check's cost and real catches

`mix gatehouse.report --friction` SHALL not fail when the gates module declares no `steps/1`, and SHALL list each step refused in the last 14 days with its refusals, the minutes its red runs took, and its real catches: refusals whose head differs from the head of the step's next passing row by a change to a code path of `verification/FR-9189`.

#### Scenario: a code fix is a real catch, a fix of the check's own file is not {#verification/FR-9191/S1}
- **GIVEN** a catch ledger with a credo refusal 20 days ago, a credo refusal fixed by a change to `lib/a.ex`, and a ceilings refusal fixed by a change to `ops/ceiling.tsv`
- **WHEN** the friction report is built
- **THEN** credo shows 1 refusal, 1.5 minutes and 1 real catch, ceilings 1 refusal, 0.5 minutes and 0 real catches, and no passing step is listed

#### Scenario: a gates module without steps does not crash the report {#verification/FR-9191/S2}
- **GIVEN** `gates:` naming a module that defines no `steps/1`
- **WHEN** `mix gatehouse.report --friction` runs
- **THEN** it prints the report

### Requirement: `verification/FR-9192` - a check of the register's warn class never refuses

Each precommit and prepush step the register of this change classes `warn` SHALL carry `warns: :report` in `Ops.Gates`, so its findings print and are recorded in the catch ledger as `warned` and no date turns them into a refusal. The steps classed `block` SHALL keep their settings.

#### Scenario: warn-class steps are standing reports {#verification/FR-9192/S1}
- **GIVEN** `Ops.Gates`
- **WHEN** the steps of precommit and prepush are read
- **THEN** each step of the warn class has `warns: :report`

### Requirement: `verification/FR-10635` - a gate step over the VM's ceiling is red and the gate goes on

When the VM of a gate passes the ceiling of `verification/FR-1179` while steps run, the watchdog SHALL kill the running
step whose processes hold the most memory, with every process that shares its group leader, and SHALL NOT halt the VM.
The step SHALL end `failed`, with the VM's total, the ceiling, the step's own memory and the memory by kind in its
message, and the steps after it SHALL run. With no step running, the VM SHALL halt as `verification/FR-1179` says.

#### Scenario: a greedy step is red and the next step runs {#verification/FR-10635/S1}
- **GIVEN** a gate of two steps under a ceiling 300 MB over the VM's total, the first growing without end over 64 processes that each stay under the step's heap cap
- **WHEN** the gate runs
- **THEN** the first step is `failed` with a message naming `GATEHOUSE_VM_CEILING`, the second is `ok`, and the VM ends with status 0

### Requirement: `verification/FR-10636` - Credo runs in its own VM on a bounded number of schedulers

A `credo` step SHALL run in a child VM on at most 8 schedulers, and no more than the gate's VM has, over the whole tree
and over selected files alike, whether it is declared as `:credo` or as a Mix step. The child SHALL run the watchdog of
`verification/FR-1179` with the ceiling the gate's VM has.

#### Scenario: both declarations run in the bounded child {#verification/FR-10636/S1}
- **GIVEN** a gate VM of 12 schedulers and the steps `:credo` and `{:credo, {:mix, ["credo", "--strict"]}, []}`
- **WHEN** each runs with no selected files, and the first with `lib/a.ex` selected
- **THEN** each starts `mix` with `+S 8:8` in `ERL_AFLAGS`, the watchdog's start before `credo --strict`

### Requirement: `verification/FR-10632` - a later tag names where its task goes

The first word of a `{later:}` marker SHALL be its target: the id of an open change, or the path of a file of the repository, relative and inside it; the rest SHALL be its reason. The status check SHALL report an open task whose `{later:}` marker names no target, or names the task's own change.

#### Scenario: a later tag names a change or a file {#verification/FR-10632/S1}
- **GIVEN** open task 1.2 `{later: docs/measurements.md a day of 178}` with that file present, open task 1.3 `{later: c40 needs the live source}` with change c40 open, and in another change open task 1.1 `{later: v3}` and ticked task 1.2 `{later: v3}`
- **WHEN** the status check runs
- **THEN** it reports only task 1.1 `Probe`, whose marker names no open change and no file

### Requirement: `verification/FR-10633` - the archive moves later tasks to their targets

When every open task of a change is deferred by `{later:}`, the archive of the change SHALL first append each deferred task whose target resolves to that target, without its marker and naming the change and task it came from: under a new numbered group `Moved from CHANGE` of a target change's `tasks.md`, or under a `## Moved from CHANGE` heading of a target file. It SHALL tick the task's line in the archived change with `{no-behavior: moved to TARGET}` in place of the marker. It SHALL copy each file under `person/` a task moved to a change names into that change under its next free number, and the moved task SHALL name the copy. A refused archive SHALL put back every file it wrote. A change with an open task that is not deferred SHALL move nothing.

#### Scenario: the archive moves every later task to its target {#verification/FR-10633/S1}
- **GIVEN** change c17 with task 1.1 ticked, 1.2 deferred to `docs/measurements.md` and 1.3 deferred to change c40, and c40 depending on c17
- **WHEN** c40 is planned and c17 is archived
- **THEN** c40 is startable, c40's `tasks.md` gains group 2 `Moved from c17` with task 2.1 from c17 1.3, the file gains task 1.2 under `## Moved from c17`, and c17's 1.2 and 1.3 are ticked naming their targets

#### Scenario: a change with other open work moves nothing {#verification/FR-10633/S2}
- **GIVEN** change c17 with an open task that is not deferred beside its later tasks
- **WHEN** c17's later tasks would move
- **THEN** nothing moves

#### Scenario: a moved task takes its person file along {#verification/FR-10633/S3}
- **GIVEN** change c17 with a task deferred to c40 that names `person/001-run-it.md`, and c40 with a person file 001 of its own
- **WHEN** c17's later tasks move
- **THEN** c40 holds the action as `person/002-run-it.md`, naming c17 and its task at the end, the moved task names it, and c40's own file and c17's are unchanged

### Requirement: `verification/FR-9134` - a refusal names the person's command

Every `fix:` text of a `Gatehouse.Steps` step and every row of
`priv/refusal_fixes.tsv` that names a person SHALL also name, in
backticks, a `mix` command that carries that person's act.

#### Scenario: every person-deferring fix names a command {#verification/FR-9134/S1}
- **GIVEN** every step of `Gatehouse.Steps` and every row of the refusal table
- **WHEN** a fix text holds the word "person"
- **THEN** it holds a backticked command starting with `mix `

#### Scenario: test_integrity names the instruct task {#verification/FR-9134/S2}
- **GIVEN** a branch that deletes an assertion from a test file without changing its code
- **WHEN** `test_integrity` reports it
- **THEN** the finding names `mix gatehouse.instruct`

### Requirement: `verification/FR-9135` - the instruct task records a person's word

`mix gatehouse.instruct --covers GLOBS --words TEXT` SHALL commit the
index on `HEAD`, through git with no hook and empty when nothing is
staged, carrying `Approved-By: person`, `Approval-Rule: instruction`,
`Person:` the git author, `Instruction:` the words and `Covers:` the
globs, which `Gatehouse.Base.instruction/3` and
`Gatehouse.Ceilings.by_person/3` read. It SHALL refuse when
`GATEHOUSE_ACTOR` is `agent` or `runner`, when the author is not in
`persons:`, or when `--covers` or `--words` is empty.

#### Scenario: the commit is read as an instruction {#verification/FR-9135/S1}
- **GIVEN** a repository and the task run with `--covers test/a_test.exs --words "move it"`
- **WHEN** `Gatehouse.Base.instruction/3` reads `test/a_test.exs`
- **THEN** it returns the new commit, the author and "move it", and a staged file is in that commit

#### Scenario: an agent actor is refused {#verification/FR-9135/S2}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** the task runs
- **THEN** it exits non-zero and `HEAD` is unchanged

#### Scenario: empty words or an unlisted author are refused {#verification/FR-9135/S3}
- **GIVEN** `--words ""`, or an author not in `persons:`
- **WHEN** the task runs
- **THEN** it exits non-zero naming the cause and `HEAD` is unchanged

### Requirement: `verification/FR-9136` - the platform paths document

`docs/agents/platform-paths.md` SHALL list each act an agent performs in a
person's name only on their explicit word, each with its `mix` command,
and every command it names SHALL be a task the project defines.

#### Scenario: every named task exists {#verification/FR-9136/S1}
- **GIVEN** `docs/agents/platform-paths.md`
- **WHEN** each backticked `mix` task in it is looked up
- **THEN** a package under `packages/` defines its `Mix.Tasks` module

### Requirement: `verification/FR-997` — ranks are proposed from today's edges

`mix gatehouse.graph --seed-ranks` SHALL print, for each context of a layer
that has no `rank:`, a rank above every context of the same layer that it
names, with contexts on a cycle sharing one rank. It SHALL NOT propose a
change to a rank written by hand. It SHALL print each edge that breaks the
proposed order, and SHALL write no file.

#### Scenario: an acyclic graph {#verification/FR-997/S1}
- **WHEN** context `Sales` names `Catalog`, `Catalog` names nothing, and neither has a rank
- **THEN** `Sales` is proposed a rank above `Catalog`, and no edge is printed as breaking

#### Scenario: a cycle {#verification/FR-997/S2}
- **WHEN** `Stock` and `Ledgers` name each other
- **THEN** both are proposed one rank, and the edges between them are printed as breaking

#### Scenario: a hand-written rank {#verification/FR-997/S3}
- **WHEN** a context already has `rank: 5`
- **THEN** its rank stays 5, and any edge that breaks the order is printed as breaking

### Requirement: `verification/FR-998` — a new product starts with a graph step

When no `.gatehouse.exs` exists, `mix gatehouse.install` SHALL write a
`graph:` section naming the product's `lib/<app>` root and its namespace,
and SHALL list `:graph` in the `precommit` steps it writes.

#### Scenario: a generated product {#verification/FR-998/S1}
- **WHEN** install runs in a product named `shop` with no `.gatehouse.exs`
- **THEN** `.gatehouse.exs` holds `graph: [root: "lib/shop", namespace: Shop]`, and its `precommit` steps include `:graph`

### Requirement: `verification/FR-9156` - the readonly step passes what an approval wrote

The `readonly` step SHALL pass, for every actor, a read-only path under the directory `<changes>/C/` of an open change `C` (never under `<changes>/archive/`) when the working tree holds it as HEAD does and every commit between the fork and HEAD that changes it leaves there exactly the content, or the absence, that `Gatehouse.OpenSpec.Approve` writes there when it approves, with `reapprove: true`, the open changes whose directories that commit touches, run over a copy of that commit's parent tree. The replay SHALL be without `narrow:`, except for a commit that carries `Approval-Kind: narrowing` and `Approved-By: person` or `orchestrator`: it SHALL be replayed with `narrow: true` by that signer, under every rule of `verification/FR-1213`, the SCRs and settings being the parent tree's. The step SHALL judge by that content alone, never by the commit's author or an environment switch, and a trailer SHALL choose the replay and pass nothing by itself, so a person's and an orchestrator's approval pass alike. Every other change to a read-only path SHALL stay a finding, and a path whose replay fails or cannot be judged SHALL stay a finding.

#### Scenario: a genuine approval commit passes {#verification/FR-9156/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/.openspec.yaml` and `openspec/changes/*/contract.yaml`, and a base holding the draft change `c` with `proposed/contract.yaml`
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --commit` wrote, by a person `persons:` does not list, and an agent runs the `readonly` step
- **THEN** it passes

#### Scenario: an approval commit with an extra contract edit blocks {#verification/FR-9156/S2}
- **GIVEN** the base of S1
- **WHEN** the approval commit also changes a line of `openspec/changes/c/contract.yaml` that the approval did not write
- **THEN** the step blocks naming `openspec/changes/c/contract.yaml` and not `.openspec.yaml`

#### Scenario: an approval commit touching an archived change blocks {#verification/FR-9156/S3}
- **GIVEN** the base of S1 and `readonly:` also holding `openspec/changes/archive/**`, the base holding the archived change `2026-12-01-old`
- **WHEN** the approval commit also changes a file of `openspec/changes/archive/2026-12-01-old/`
- **THEN** the step blocks naming that file

#### Scenario: an orchestrator's approval passes {#verification/FR-9156/S4}
- **GIVEN** the base of S1
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --by orchestrator --commit` wrote, trailer `Approved-By: orchestrator`
- **THEN** the step passes

#### Scenario: a person's narrowing passes {#verification/FR-9156/S5}
- **GIVEN** the commit a person's `--narrow --commit` wrote over a covered narrowing, and that commit with one more line in the contract
- **WHEN** an agent runs the `readonly` step on each
- **THEN** the first passes, and the second blocks naming the contract

### Requirement: `verification/FR-1424` - the messages of a commit range are judged for Cyrillic

The platform SHALL judge the message of every commit of a git range, merges and fixups included, and SHALL refuse the range when a message holds Cyrillic, whatever the checkout's `text:` settings. A finding SHALL name the commit sha and the message line and SHALL NOT quote the text. A range git cannot list SHALL be an error, never a pass.

#### Scenario: English messages pass and old history is not judged {#verification/FR-1424/S1}
- **GIVEN** a base commit whose message holds Cyrillic and a new English commit
- **WHEN** the range from the base is judged
- **THEN** it passes

#### Scenario: a Russian quote in a person trailer {#verification/FR-1424/S2}
- **GIVEN** a new commit whose line 4 is a `Person:` trailer holding Cyrillic
- **WHEN** the range is judged
- **THEN** the finding names the sha and line 4 and does not repeat the text

#### Scenario: a merge commit and a fixup {#verification/FR-1424/S3}
- **GIVEN** a merge commit and a `fixup!` commit whose messages hold Cyrillic, and a clean commit between
- **WHEN** the range is judged
- **THEN** exactly the merge and the fixup are named

#### Scenario: an unreadable range fails closed {#verification/FR-1424/S4}
- **GIVEN** a range naming a ref that does not exist
- **WHEN** it is judged
- **THEN** the result is an error naming that git could not read it

#### Scenario: one message text {#verification/FR-1424/S5}
- **GIVEN** a message string whose line 3 holds Cyrillic
- **WHEN** it is judged
- **THEN** line 3 is named, and an English string passes

### Requirement: `verification/FR-1425` - `mix gatehouse.githooks --only commit-msg` installs the message hook alone

`mix gatehouse.githooks --only commit-msg` SHALL set `core.hooksPath` to a gatehouse directory that holds the `commit-msg` hook and no `pre-commit` or `pre-push`, so a clone that commits for a person gets the language check without a local prepush pass. Any other `--only` value SHALL be refused and install nothing. A later plain run SHALL replace the path with the full hooks.

#### Scenario: the hook directory holds the message hook alone {#verification/FR-1425/S1}
- **GIVEN** a checkout with no hooks path
- **WHEN** the task runs with `--only commit-msg`
- **THEN** the hooks path names a directory with `commit-msg` and without `pre-push` and `pre-commit`

#### Scenario: a Cyrillic person trailer is refused at commit {#verification/FR-1425/S2}
- **GIVEN** that checkout with `text: [cyrillic: :forbid]`
- **WHEN** a commit holds Cyrillic on line 3
- **THEN** git refuses it naming line 3, and an English commit succeeds

#### Scenario: an unknown value {#verification/FR-1425/S3}
- **GIVEN** a checkout with no hooks path
- **WHEN** the task runs with `--only pre-push`
- **THEN** it raises a usage error and the hooks path is unset

#### Scenario: a full install replaces it {#verification/FR-1425/S4}
- **GIVEN** a checkout installed with `--only commit-msg`
- **WHEN** the task runs with no option
- **THEN** the hooks path names the full hooks directory

### Requirement: `verification/FR-1426` - every landing path judges its commit messages before it lands

The loop's landing, the land queue's landing and the person commit helper SHALL judge the messages they carry or write and SHALL fail closed, naming the sha and the message line. The loop landing SHALL judge the merge subject and body and the commits of `base..HEAD` after its rebase, before its gate, and report them as gate findings. The queue landing SHALL fail at step `messages` before its finish gate runs. `approve --commit` SHALL refuse Cyrillic in the person or a trailer before it writes a file.

#### Scenario: English messages land {#verification/FR-1426/S1}
- **GIVEN** a loop branch with English messages over a base holding Cyrillic history
- **WHEN** it is landed
- **THEN** it lands

#### Scenario: a Russian quote in a person trailer stops the loop landing {#verification/FR-1426/S2}
- **GIVEN** a branch commit whose line 3 holds Cyrillic
- **WHEN** it is landed
- **THEN** the result is a gate finding at step `messages` naming the sha and line 3, and the base is unchanged

#### Scenario: a fixup and a merge inside the branch {#verification/FR-1426/S3}
- **GIVEN** a branch with a merge commit and a `fixup!` commit holding Cyrillic
- **WHEN** it is landed
- **THEN** both shas are named and the earlier clean commit is not

#### Scenario: a Russian merge subject {#verification/FR-1426/S4}
- **GIVEN** a landing whose subject holds Cyrillic
- **WHEN** it is landed
- **THEN** it fails at step `messages` before anything is merged

#### Scenario: the queue refuses a lane {#verification/FR-1426/S5}
- **GIVEN** a queued lane whose last commit is a `fixup!` holding Cyrillic
- **WHEN** the queue runs
- **THEN** the entry fails at step `messages` naming the sha, and no finish gate step ran

#### Scenario: the queue lands an English lane {#verification/FR-1426/S6}
- **GIVEN** a queued lane with English messages over Cyrillic history
- **WHEN** the queue runs
- **THEN** it lands

#### Scenario: a Cyrillic person {#verification/FR-1426/S7}
- **GIVEN** `approve` with `commit: true` and a person holding Cyrillic
- **WHEN** it runs
- **THEN** it returns an error naming `Person`, writes no file and commits nothing

#### Scenario: a Cyrillic trailer {#verification/FR-1426/S8}
- **GIVEN** `approve` with an extra trailer holding Cyrillic, then one in English
- **WHEN** each runs
- **THEN** the first is refused naming the trailer key and the second commits

### Requirement: `verification/FR-9202` - an archive commit passes the readonly step as the archive tool's act

Beside `verification/FR-9155`, the `readonly` step SHALL pass a read-only path that exactly one first-parent commit since the fork changed, and the working tree leaves unchanged, when that commit archives a change and the path's content in it equals what `Gatehouse.OpenSpec.Archive` writes archiving the commit's changes over its parent. A commit archives a change when the parent holds the change's directory open, and the commit no longer does and holds a dated archive directory of it that the parent lacks; a file the commit deletes or renames in a change that stays open SHALL NOT count that change as archived. A path another commit also changed, or whose content differs from the replayed archive, SHALL be judged as before.

#### Scenario: an archive of files the branch added passes {#verification/FR-9202/S1}
- **GIVEN** read-only `openspec/specs/**` and `openspec/changes/archive/*/contract/**`, and a branch that added `contract/c_test.exs` to change c before a commit archiving c
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

#### Scenario: any other edit in those paths is still refused {#verification/FR-9202/S2}
- **GIVEN** the branch of S1, with the archived `contract/c_test.exs` edited in the archive commit, or in a commit after it
- **WHEN** the readonly step runs as an agent
- **THEN** it reports the archived `contract/c_test.exs` each time

#### Scenario: a file deleted in a change that stays open {#verification/FR-9202/S3}
- **GIVEN** read-only `openspec/specs/**`, and a commit that archives change c and deletes `notes.md` of change d, whose delta adds to the same spec
- **WHEN** the readonly step runs as an agent
- **THEN** it replays the archive of c alone and passes

### Requirement: `verification/FR-1301` - one command archives a change and its lock

`mix gatehouse.openspec.archive <change>` SHALL run `openspec archive
<change> --yes` and, when `lock:` is set, rewrite the obligation lock from
the living specs, and SHALL exit non-zero with the refusal and leave the
lock unwritten when the archive refuses. The loop's archive and the
reviewer's landing steps SHALL archive through it.

#### Scenario: the lock follows the archive {#verification/FR-1301/S1}
- **GIVEN** a fixture change that adds a requirement, under a project with `lock:` set
- **WHEN** the command runs for it
- **THEN** it exits 0, the requirement is in the living spec, and the lock has its row

#### Scenario: a refused archive {#verification/FR-1301/S2}
- **GIVEN** a fixture change that `openspec archive` refuses
- **WHEN** the command runs for it
- **THEN** it exits non-zero printing the refusal, and the lock file is unchanged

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

### Requirement: `verification/FR-1271` - a change's metadata holds only known keys

`mix gatehouse.openspec.check` SHALL report a finding for each top-level key of an open change's `.openspec.yaml` that is neither in the dialect's key list nor in the product's `openspec: [metadata_keys:]`, naming the key, the change and the nearest known key. It SHALL also report a `hold:` that is not non-empty text, a `hold_by:` other than `person`, its synonym `owner` or `orchestrator`, a `hold_by:` without a `hold:`, and a `{hold:}` or `{skip:}` task marker with no reason. The loop's watch SHALL start no run of a change with such a finding and SHALL open one inbox item for the orchestrator naming the finding. Archived changes SHALL NOT be checked. Every reader of a change's metadata SHALL read `hold_by: owner` as `hold_by: person`.

#### Scenario: a misspelled hold {#verification/FR-1271/S1}
- **GIVEN** an open change whose `.openspec.yaml` sets `hlod: owner review`
- **WHEN** `mix gatehouse.openspec.check` runs and the watch ticks
- **THEN** the check fails naming `hlod`, the change and `hold`, and the watch starts no run of the change and lists one inbox item naming `hlod`

#### Scenario: hold values {#verification/FR-1271/S2}
- **GIVEN** three open changes, one with `hold: ""`, one with `hold: x` and `hold_by: lane`, and one with `hold_by: person` and no `hold:`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports one finding for each change

#### Scenario: a product's own key {#verification/FR-1271/S3}
- **GIVEN** a product whose `openspec: [metadata_keys: ["owner_team"]]` is set and an open change with `owner_team: billing`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports nothing for the key

#### Scenario: a hold by the owner {#verification/FR-1271/S4}
- **GIVEN** an open change with `hold: deferred by the owner` and `hold_by: owner`
- **WHEN** its metadata is read and `mix gatehouse.openspec.check` runs
- **THEN** `hold_by` reads `person` and the check reports nothing for the change

### Requirement: `verification/FR-1272` - an agent's diff cannot place or lift a hold

Under `GATEHOUSE_ACTOR` `agent` or `runner`, a diff against the base that adds, changes or removes `hold:` or `hold_by:` in a change's `.openspec.yaml`, or a `{hold:}` or `{skip:}` marker in its `tasks.md`, SHALL be a finding that names the line and `mix lagrange.loop hold` or `unhold` as what a person or the orchestrator runs, as `verification/FR-1009` does for an approval. Any other actor SHALL get no finding from this rule.

#### Scenario: an agent removes a hold {#verification/FR-1272/S1}
- **GIVEN** a base whose change C sets `hold: x`, and an agent's diff that removes the line
- **WHEN** the check runs under `GATEHOUSE_ACTOR=agent`
- **THEN** it reports one finding naming C's `.openspec.yaml`, the line and `mix lagrange.loop unhold`

#### Scenario: an agent drops a task marker {#verification/FR-1272/S2}
- **GIVEN** a base whose `tasks.md` of C marks task 1.2 `{skip: y}`, and a runner's diff that ticks 1.1 and drops the marker
- **WHEN** the check runs under `GATEHOUSE_ACTOR=runner`
- **THEN** it reports one finding for the marker and none for the tick

#### Scenario: a person's diff {#verification/FR-1272/S3}
- **GIVEN** the diffs of S1 and S2
- **WHEN** the check runs with `GATEHOUSE_ACTOR` unset
- **THEN** it reports no finding from this rule

### Requirement: `verification/FR-9200` - the OpenSpec check judges what a change touches, never history

`mix gatehouse.openspec.check` SHALL report no finding in a file under
`openspec/changes/archive/` unless the diff it judges touches that file or its
change. By default, and with `--base REF`, a finding SHALL block only when the
diff between the working tree and where HEAD left the base (`Gatehouse.Base`)
touches its file or a file of the change that holds it; every other finding
SHALL print as one count per check and SHALL NOT block. An `unlinked` finding
in the diff SHALL block only when the base's copy of its file does not hold
its id. With `--all` the check SHALL sweep the whole tree and fail only when a
check's count of blocking findings rises over its row in
`openspec/check.baseline`, or the file holds no row for a check of
`Gatehouse.OpenSpec.checks/0`; a sweep whose counts fell SHALL rewrite the
file. `--baseline` SHALL write the file from the sweep. Without the file a
sweep SHALL block on every blocking finding. `mix
gatehouse.openspec.tree_check SHA` SHALL count a status finding only in what
SHA changed since it left the base, unless `--all` is given. Lagrange's own
`openspec/check.baseline` SHALL hold a row for every check of the registry.

#### Scenario: an archived change counts only when touched {#verification/FR-9200/S1}
- **GIVEN** an archived change whose contract has a finding
- **WHEN** the check sweeps the tree, or judges a diff that does not touch it
- **THEN** no finding blocks
- **AND** a diff that touches the archived contract blocks on it

#### Scenario: the diff scope {#verification/FR-9200/S2}
- **GIVEN** a stray change directory on the base and a new one in the diff
- **WHEN** the check judges the diff
- **THEN** only the new directory blocks, and the old one prints as one finding outside the diff

#### Scenario: the ratchet {#verification/FR-9200/S3}
- **GIVEN** a baseline written over one finding
- **WHEN** the sweep finds the same one, then a second, then none
- **THEN** the first sweep passes, the second fails naming the baseline, and the third passes and rewrites the row to 0

#### Scenario: a check with no row {#verification/FR-9200/S4}
- **GIVEN** a baseline with no row for one check of the registry
- **WHEN** the check sweeps the tree with `--all`
- **THEN** it fails naming that check

#### Scenario: unlinked is debt {#verification/FR-9200/S5}
- **GIVEN** a spec with an unlinked scenario on the base, and a diff that adds a second unlinked scenario to the same file
- **WHEN** the check judges the diff
- **THEN** only the added scenario blocks

#### Scenario: Lagrange's baseline covers the registry {#verification/FR-9200/S6}
- **GIVEN** the Lagrange tree
- **WHEN** its precommit runs the ops suite's baseline test
- **THEN** every check of `Gatehouse.OpenSpec.checks/0` has a row in `openspec/check.baseline`

### Requirement: `verification/FR-10454` - a law of a posted document draws its lines and compares the rows it moves

The laws `idempotent` and `inverse` (`testing/FR-1265`) and `commutes` and
`conserves` (`verification/FR-1244`) SHALL draw each row of the resource
with its lines: one to three rows of each `has_many` relationship whose
destination attribute does not admit nil, seeded with the row's key, its
tenant key and its required parents. Each law SHALL compare the rows of the
tenant-scoped resources of the resource's domain, of the resources its
relationships reach, and of the domains or resources its `on:` option
names. The `inverse` law SHALL read its `measure` with the calculations and
aggregates it names loaded through the data layer. A law that declares
`on:` SHALL fail when no draw of its action added, changed or removed a
row of those resources, naming them.

#### Scenario: an engine that posts nothing {#verification/FR-10454/S1}
- **GIVEN** a document with lines whose `post` marks it posted and writes no movement, and `idempotent`, `inverse`, `commutes` and `conserves` declared with `on:` naming the domain of the movements
- **WHEN** each derived property runs
- **THEN** each fails, saying no draw moved a row of that domain

#### Scenario: a repeated post writes its movements again {#verification/FR-10454/S2}
- **GIVEN** a document whose `post` writes one movement per line each time it runs, and `idempotent :post, on: [...]`
- **WHEN** the derived property runs
- **THEN** it fails, printing the drawn document with its lines and the movement the second post added

#### Scenario: an unpost that leaves a movement {#verification/FR-10454/S3}
- **GIVEN** `inverse :unpost, of: :post, measure: expr(moved)`, where `moved` is an aggregate over the document's movements, and an `unpost` that keeps one movement
- **WHEN** the derived property runs
- **THEN** it fails, printing the measure read from the data layer before the post and after the unpost

#### Scenario: a transfer that writes the receipt without the issue {#verification/FR-10454/S4}
- **GIVEN** `conserves :net, over: [:post]`, where `net` sums the document's movements, and a `post` that writes only the receipt of each line
- **WHEN** the derived property runs
- **THEN** it fails naming the measure

#### Scenario: movements of a domain the document reaches {#verification/FR-10454/S5}
- **GIVEN** a document whose `post` writes movements, in another domain reached through its `has_many`, that depend on the order of posting, and `commutes [:post]` without `on:`
- **WHEN** the derived property runs
- **THEN** it fails, naming the movement rows the two orders leave

### Requirement: `verification/FR-1006` — a coverage row links a product scenario to a platform scenario

When the `openspec: [coverage:]` setting names a map, `ScenarioLinks`
SHALL count a product scenario as linked by a row naming it and a platform
scenario or requirement id, when an `upstream:` root's living specs hold
the platform id. With no `coverage:` setting, links SHALL be counted as
before.

#### Scenario: a mapped scenario is linked {#verification/FR-1006/S1}
- **GIVEN** a product scenario `orders/FR-001/S1` that no product test keys, and an upstream whose living specs hold `accounts/FR-047/S1`
- **WHEN** the map holds `orders/FR-001/S1` and `accounts/FR-047/S1`, and the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

#### Scenario: a requirement id links the row {#verification/FR-1006/S2}
- **GIVEN** the same upstream, and a row naming `accounts/FR-047` instead of the scenario
- **WHEN** the OpenSpec check runs
- **THEN** `orders/FR-001/S1` is not reported unlinked

### Requirement: `verification/FR-1007` — a coverage row that no longer holds fails

A coverage row SHALL be a failing finding, naming the row and why, when
no upstream living spec holds its platform id, or when no living product
spec holds its product scenario.

#### Scenario: a bump that retires the platform scenario fails {#verification/FR-1007/S1}
- **GIVEN** the row of `verification/FR-1006/S1`, and an upstream root whose new version no longer holds `accounts/FR-047/S1`
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row and the platform id, and `orders/FR-001/S1` is reported unlinked

#### Scenario: a row for a retired product scenario fails {#verification/FR-1007/S3}
- **GIVEN** a row naming a product scenario that no living product spec holds
- **WHEN** the OpenSpec check runs
- **THEN** the step fails, naming the row as stale

### Requirement: `verification/FR-10471` - a task a product's person marker holds from the loop is a person item

`Gatehouse.OpenSpec.PersonQueue.items/2` SHALL list an unticked task whose line or notes contain one of the product's `openspec: [person_markers:]` texts, which the loop skips as attended (`coding-loop/FR-891`), as an item of the person queue, typed as an attended task is (`verification/FR-1067`). Without the setting the queue SHALL read the task as before.

#### Scenario: a product marker on a line or a note makes a person item {#verification/FR-10471/S1}
- **GIVEN** `person_markers: ["ЧЕЛОВЕК-КОММИТ"]`, an open task carrying it on its line, one carrying it on a note under it, a ticked one carrying it and an open one without it
- **WHEN** the person queue is read
- **THEN** it lists the two open marked tasks as `external-action` items and nothing else

#### Scenario: no setting, no item {#verification/FR-10471/S2}
- **GIVEN** the tasks of S1 and no `person_markers`
- **WHEN** the person queue is read
- **THEN** it lists no item

### Requirement: `verification/FR-10453` - a tick holds only what its task gate proved

`task_ledger` SHALL refuse an agent's tick whose task line or notes hold a `{later:}` marker or a waits note. In the runner's task gate, which names its result file in `GATEHOUSE_TASK_GATE` (`{"passed": [PATH]}`), it SHALL refuse a tick whose cited `Caught-by:` file is not among the files that ran green; a result file that cannot be read SHALL count as none green. The runner's front check of a tick SHALL run, besides the steps the diff selects, every existing `Caught-by:` file of the behaviour tasks ticked in the working tree and open at HEAD, within the front check's time budget, and write the result file before the guards run. The ledger SHALL judge the same ticks. A cited file that is red or missing SHALL NOT keep a green one from being named. A `task_ledger` that runs on another host SHALL read the result file the runner wrote.

#### Scenario: a Caught-by file the task gate ran green passes {#verification/FR-10453/S1}
- **GIVEN** a tick of 2.2 citing `Caught-by: test/a_test.exs:3`
- **WHEN** `task_ledger` runs with a result naming `test/a_test.exs`
- **THEN** it passes

#### Scenario: a Caught-by file the task gate did not run green is refused {#verification/FR-10453/S2}
- **GIVEN** the same tick
- **WHEN** `task_ledger` runs with a result naming another file, or with a result file that does not exist
- **THEN** it refuses, naming task 2.2 and `test/a_test.exs`; outside a task gate it passes

#### Scenario: a tick holding a later or waits note is refused {#verification/FR-10453/S3}
- **GIVEN** a tick of 2.2 marked `{later: live check}`, or one with the note `Waits on 2.1 landing.`
- **WHEN** `task_ledger` runs, in a task gate or out of one
- **THEN** it refuses, naming task 2.2

#### Scenario: the front check runs the Caught-by file and the tick closes {#verification/FR-10453/S4}
- **GIVEN** a coder turn that writes task 1.1's record citing `test/a_test.exs`
- **WHEN** the focused run of `test/a_test.exs` exits 0
- **THEN** the guards read a result naming it and task 1.1 closes

#### Scenario: a failed Caught-by file keeps the tick open {#verification/FR-10453/S5}
- **GIVEN** the same turn
- **WHEN** the focused run exits 1
- **THEN** the guards read an empty result, `task_ledger` refuses, and task 1.1 does not close

#### Scenario: a green Caught-by file outside the diff passes, a red or a missing one is refused {#verification/FR-10453/S6}
- **GIVEN** a tick of 1.1 citing a test file that the branch does not change
- **WHEN** the front check runs with that file green, red, or missing
- **THEN** the task closes for the green one; for the red and the missing one `task_ledger` refuses, naming the file

#### Scenario: a red or missing Caught-by file does not hide a green one {#verification/FR-10453/S7}
- **GIVEN** a tick citing a green, a red and a missing test file
- **WHEN** the front check runs
- **THEN** the result names the green file, and `task_ledger` refuses the other two only

#### Scenario: a tick already committed on the branch is not judged again {#verification/FR-10453/S8}
- **GIVEN** a branch whose earlier commit ticked 1.1, which main does not hold
- **WHEN** the front check of 1.2 runs
- **THEN** it proves the files of 1.2 only and `task_ledger` does not refuse 1.1

#### Scenario: a ledger on another host reads the result file {#verification/FR-10453/S9}
- **GIVEN** `GATEHOUSE_TASK_GATE` naming a file in the git directory
- **WHEN** the loop host's `mix` sends the command to a seat
- **THEN** the command there reads the same content, and the file does not appear in the work tree

### Requirement: `verification/FR-1291` - the archive commit carries the archive index row

Every step that archives a change on a branch (`Lagrange.Loop.Finish.archive/2` and the landing reference's archive step) SHALL write `openspec/changes/archive/INDEX.tsv` with `mix gatehouse.openspec.archive_index --write` before it commits, so the commit that adds the archived directory holds its row. The process check SHALL fail a tree that has an archived directory with no row, naming the change and the command that writes the index.

#### Scenario: the loop's archive commit holds the row {#verification/FR-1291/S1}
- **GIVEN** a fixture repository with an index and a finished change `add-x`
- **WHEN** `Finish.archive/2` archives `add-x`
- **THEN** the commit it makes adds the directory `archive/DATE-add-x` and a row for `add-x` in `INDEX.tsv`, and `mix gatehouse.openspec.archive_index` exits 0

#### Scenario: an archive without its row is red on a product's tree {#verification/FR-1291/S2}
- **GIVEN** a product-shaped fixture with an index and a change archived by `openspec archive` with no index write
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it exits non-zero with a finding naming `add-x has no row` and `mix gatehouse.openspec.archive_index --write`

### Requirement: `verification/FR-1337` - the platform configures the mechanisms its rules name

The platform's own repository SHALL configure `readonly:` with
`openspec/specs/**`, `openspec/changes/*/contract.yaml`,
`openspec/principles.md` and the packaged principles template, and
`openspec: [tick_requires:]` with `Fault-injection:` and `Caught-by:`.
The plugin's hook file SHALL register the contract guard for every tool
that writes a file, and the repository's own agent settings SHALL register
no hook the plugin also registers.

#### Scenario: an agent's spec edit is refused at commit {#verification/FR-1337/S1}
- **GIVEN** the platform repository and an agent actor whose staged diff edits `openspec/specs/gates/spec.md`
- **WHEN** the `readonly` step runs
- **THEN** it fails naming the path and the glob `openspec/specs/**`

#### Scenario: a person's spec edit is reported {#verification/FR-1337/S2}
- **GIVEN** the same diff under a person actor
- **WHEN** the `readonly` step runs
- **THEN** it passes with a warning naming the path

#### Scenario: a tick without its evidence lines is refused {#verification/FR-1337/S3}
- **GIVEN** an agent's diff that ticks a task with no `{no-behavior: ...}` marker and no indented `Fault-injection:` and `Caught-by:` lines
- **WHEN** the `task_ledger` step runs
- **THEN** it fails naming the task and both missing lines

#### Scenario: a product gets the contract guard from the plugin {#verification/FR-1337/S4}
- **GIVEN** the plugin's hook file and a repository whose own settings register no hook
- **WHEN** an agent's `Edit` targets `openspec/changes/x/contract.yaml`
- **THEN** the plugin's hook refuses it with exit 2, and the platform repository's own settings name no `PreToolUse` hook

### Requirement: `verification/FR-1338` - no new gate mechanism outside its owner change

The framework gate SHALL fail an agent's diff that adds a field to the gate
step structure, a read of a new environment variable named `GATEHOUSE_*`
or `LAGRANGE_*` in package or framework code, or a new file under the
framework's baselines directory, unless a commit of the range names an
owner change of the step's list in its `Change:` trailer or the diff edits
that owner's change directory. The same finding SHALL be reported, not
blocking, for any other actor.

#### Scenario: a new environment switch outside the owners fails {#verification/FR-1338/S1}
- **GIVEN** an agent's diff adding `System.get_env("GATEHOUSE_NEW_KNOB")` to `packages/gatehouse/lib/gatehouse/gates.ex`, the base reading that name nowhere, and no owner named
- **WHEN** the `mechanism_freeze` step runs
- **THEN** it fails naming the file, the variable and the owner list

#### Scenario: the owner change may add it {#verification/FR-1338/S2}
- **GIVEN** the same diff in a commit carrying `Change: declare-gatehouse-settings-in-one-schema`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: a new step field or baseline file fails {#verification/FR-1338/S3}
- **GIVEN** an agent's diff that adds `budget: nil` to the step `defstruct` and a new file `ops/baselines/new.tsv`, with no owner named
- **WHEN** the step runs
- **THEN** it fails with one finding for the field and one for the file

#### Scenario: an existing variable read in a new place passes {#verification/FR-1338/S4}
- **GIVEN** an agent's diff adding a read of `GATEHOUSE_ACTOR`, which the base already reads
- **WHEN** the step runs
- **THEN** it passes

### Requirement: `verification/FR-1135` - an accepted SCR may rewrite the task it covers

The `Gatehouse.OpenSpec.TaskLedger` check SHALL accept a change to a
task's text when an SCR under the changes directory has a `Covers:` line
naming that task as `<tasks path>#<task number>` and is accepted: it
holds a line `Decision: accepted ...`, `Status: accepted` or `Status:
applied`. For an agent actor, the SCR SHALL count only as the base holds
it; an acceptance added by the agent's own diff SHALL NOT count. A text
change no accepted SCR covers, a lost task and a tick without its lines
SHALL be judged as `verification/FR-1004` says.

#### Scenario: a person applies an accepted SCR {#verification/FR-1135/S1}
- **GIVEN** a work branch whose diff rewrites task 2.3 and adds an SCR with `Covers: <tasks path>#2.3` and `Decision: accepted as proposed`
- **WHEN** the check runs for a person
- **THEN** it ends `ok`

#### Scenario: an agent applies an SCR accepted on the base {#verification/FR-1135/S2}
- **GIVEN** a base that holds an accepted SCR covering task 2.3
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check ends `ok`

#### Scenario: an agent cannot accept its own SCR {#verification/FR-1135/S3}
- **GIVEN** a base with no SCR
- **WHEN** an agent's diff adds an SCR with `Status: decided`, `Decision: accepted as proposed` and `Covers: <tasks path>#2.3`, and rewrites task 2.3
- **THEN** the check blocks and names task 2.3

#### Scenario: an open or uncovering SCR changes nothing {#verification/FR-1135/S4}
- **GIVEN** a base that holds an SCR covering task 2.3 with only a `Recommended:` line, and an accepted SCR covering task 2.2
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check blocks and names task 2.3, and for a person it ends `warned`

#### Scenario: a rejected SCR does not sanction {#verification/FR-1135/S5}
- **GIVEN** a base that holds an SCR covering task 2.3 with `Decision: rejected`
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check blocks and names task 2.3

### Requirement: `verification/FR-9155` - the readonly step passes what an archive wrote

The `readonly` step SHALL pass, for every actor, a read-only path that the archive of a change `C` explains, judged by the diff alone and never by an environment switch or a trailer: a file `<changes>/C/X` the diff deletes, or `<changes>/archive/<YYYY-MM-DD>-C/X` it adds, where the working tree's `<changes>/archive/<YYYY-MM-DD>-C/X` holds exactly the content the base holds at `<changes>/C/X`, the base holding `<changes>/C/` and not that archive directory, and the working tree holding that archive directory and not `<changes>/C/`; and a path under `<root>/specs/` whose working-tree content, or absence, equals what `Gatehouse.OpenSpec.Archive` writes there when it archives each such `C`, as the working tree's archive directory holds it, in a copy of the base's OpenSpec tree. Every other change to a read-only path in the same diff SHALL stay a finding, and a path that cannot be judged SHALL stay a finding.

#### Scenario: a pure move into the archive passes {#verification/FR-9155/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml` and `openspec/changes/archive/*/contract/**`, and a base holding the change `c` with `contract.yaml` and `contract/c_test.exs`
- **WHEN** an agent's diff moves `openspec/changes/c/` to `openspec/changes/archive/2026-12-08-c/` with every file unchanged and the `readonly` step runs
- **THEN** it passes

#### Scenario: a contract edited in the move blocks {#verification/FR-9155/S2}
- **GIVEN** the base of S1
- **WHEN** the diff moves the change and also changes `contract/c_test.exs` in its archived copy
- **THEN** the step blocks naming `openspec/changes/archive/2026-12-08-c/contract/c_test.exs` and not `contract.yaml`

#### Scenario: specs synced by the archive pass {#verification/FR-9155/S3}
- **GIVEN** `readonly:` also holding `openspec/specs/**`, and a change `c` whose delta adds a requirement to `openspec/specs/orders/spec.md`
- **WHEN** the diff is what `Gatehouse.OpenSpec.Archive` wrote archiving `c` and the step runs
- **THEN** it passes

#### Scenario: a spec edit the archive did not write blocks {#verification/FR-9155/S4}
- **GIVEN** the archive of S3
- **WHEN** the diff also changes one line of `openspec/specs/orders/spec.md` that the delta does not write
- **THEN** the step blocks naming `openspec/specs/orders/spec.md`

### Requirement: `verification/FR-1110` - tasks that need a person at the machine are listed together

The person queue SHALL list an unticked attended task as a `machine`
item, not an `external-action` item, when its text says
`{person: machine}`, runs `mix test.live` or sets
`LAGRANGE_INTEGRATION_CLI`, with `mix lagrange.loop doctor` as its
command. Machine items SHALL be listed together.

#### Scenario: an integration task is a machine item {#verification/FR-1110/S1}
- **GIVEN** a fixture tree with two changes, one holding an unticked attended task that runs `mix test.live` and one holding an unticked `{person: machine}` task, and a third attended task that edits `.gatehouse.exs`
- **WHEN** the person queue is listed
- **THEN** the first two are `machine` items next to each other with `mix lagrange.loop doctor` as their command, and the third is an `external-action` item

### Requirement: `verification/FR-9102` - five generators write the shapes agents repeat

`mix lagrange.gen.change`, `lagrange.gen.source_rule`, `lagrange.gen.steward_rule`, `lagrange.gen.loop_host_task` and `lagrange.gen.gate_entry` SHALL each write the new files of their shape, with every id drawn from the repository's id counter, and a test whose body fails until it is written. Each SHALL print the list of what is left to write.

#### Scenario: a change skeleton holds every artifact {#verification/FR-9102/S1}
- **GIVEN** a name and two requirements
- **WHEN** `lagrange.gen.change` runs
- **THEN** the change holds metadata, proposal, design with an Evidence section, tasks, a delta spec, a contract keyed to both ids and a failing test

#### Scenario: each other shape writes its files and a failing test {#verification/FR-9102/S2}
- **GIVEN** a name for a source rule, a steward rule, a loop host task and a gate entry
- **WHEN** each generator runs
- **THEN** each writes its files, one test fails with "body not written", and the left-to-write list is not empty

### Requirement: `verification/FR-9103` - a generator never overwrites and checks the name first

A generator SHALL refuse when any file it would write exists, naming the file, and SHALL write nothing then. It SHALL refuse a name that is not letters, digits, dashes, underscores or spaces, and an unknown shape.

#### Scenario: an existing file stops the run {#verification/FR-9103/S1}
- **GIVEN** the source rule file of the name already exists
- **WHEN** `lagrange.gen.source_rule` runs with that name
- **THEN** it fails naming the file, the file is unchanged and its test file is not written

#### Scenario: a bad name or shape is refused {#verification/FR-9103/S2}
- **WHEN** a generator runs with the name `../escape` or an unknown shape
- **THEN** it fails and writes nothing

### Requirement: `verification/FR-9104` - a named change gets the requirement

With `--change NAME` a generator SHALL append its requirement to `openspec/changes/NAME/specs/CAPABILITY/spec.md`, creating the file under an `## ADDED Requirements` heading when absent.

#### Scenario: two generators share one delta spec {#verification/FR-9104/S1}
- **WHEN** two generators of the same capability run with the same `--change`
- **THEN** the spec holds one heading and both requirements

### Requirement: `verification/FR-9105` - ids come from the counter and the task reports

Without a test override a generator SHALL reserve its ids with the repository's id counter. The mix task SHALL print the ids, each written file and what is left to write, and fail with usage when no name is given.

#### Scenario: ids are reserved in order {#verification/FR-9105/S1}
- **GIVEN** a capability whose highest id is 40
- **WHEN** ids are drawn twice
- **THEN** the draws are 41 and 42, then 43

#### Scenario: the task prints its report {#verification/FR-9105/S2}
- **WHEN** `mix lagrange.gen.change print-me` runs
- **THEN** it prints `ids:`, one `wrote` line per file and `left to write:`

### Requirement: `verification/FR-9121` - the readonly step passes a path only persons changed

The `readonly` step SHALL pass, for every actor, a path matching a `readonly:` glob when every commit between where HEAD left the base and HEAD that changes it is a person commit and the working tree leaves it as committed. A person commit SHALL be the one `verification/FR-1277` recognizes: it carries `Approved-By: person` and a `Person:` trailer whose email is the commit's author email and is listed in `persons:` of `.gatehouse.exs` as the base holds it. A path any other commit changes, or the working tree changes, SHALL stay a finding.

#### Scenario: a person's archive passes an agent's run {#verification/FR-9121/S1}
- **GIVEN** `readonly: ["openspec/specs/**"]`, `persons: ["p@example.com"]` and one commit authored by `p@example.com` with `Approved-By: person` and `Person: P <p@example.com>` that modifies, deletes and adds files under `openspec/specs/`
- **WHEN** the step runs with the agent actor
- **THEN** it passes

#### Scenario: an agent commit in the range blocks its path {#verification/FR-9121/S2}
- **GIVEN** the person commit of S1 changing `a` and `b`, then an agent commit changing `a`
- **WHEN** the step runs with the agent actor
- **THEN** it blocks naming `a` and not `b`

#### Scenario: a person-looking author is not enough {#verification/FR-9121/S3}
- **GIVEN** a commit authored by `p@example.com` without the trailers, or an agent's commit carrying copied trailers, or a commit whose author and `Person:` the range itself added to `persons:`
- **WHEN** the step runs with the agent actor
- **THEN** it blocks naming the path

### Requirement: `verification/FR-9170` - the readonly step passes a staged approval

The `readonly` step SHALL pass a read-only path of an open change that is staged and not committed when `Gatehouse.OpenSpec.Approve`, replayed over a copy of HEAD for every open change the index touches, writes exactly the staged content, and the actor is one that may approve. The approval SHALL name the signer of a narrowing to the hooks of its own commit in `GATEHOUSE_NARROWED_BY`, unset for any other approval, and the replay SHALL then be that signer's narrowing; an `agent` or a `runner` SHALL pass nothing by it. One path outside those changes, or one path whose content differs, SHALL leave every read-only path of that index a finding.

#### Scenario: two approvals staged together pass {#verification/FR-9170/S1}
- **GIVEN** two open changes whose proposals are in HEAD, both approved by `Gatehouse.OpenSpec.Approve` and staged
- **WHEN** the step runs for a person
- **THEN** it holds no finding

#### Scenario: one changed byte refuses both {#verification/FR-9170/S2}
- **GIVEN** the same index with one more line in the second contract, and another with a file of `lib/` beside the approvals
- **WHEN** the step runs for a person
- **THEN** each names both contracts

#### Scenario: an agent's index stays refused {#verification/FR-9170/S3}
- **GIVEN** the index of S1
- **WHEN** the step runs for an `agent` and for a `runner`
- **THEN** each names both contracts

#### Scenario: a staged narrowing passes for its signer {#verification/FR-9170/S4}
- **GIVEN** a covered narrowing by a person, and one by the orchestrator where the product lets it, each staged
- **WHEN** the step runs inside the approval's commit, without the signer named, and with the signer named for an `agent` and a `runner`
- **THEN** it passes the first and names the contract in the others

#### Scenario: a staged narrowing with an edit stays refused {#verification/FR-9170/S5}
- **GIVEN** a person's staged narrowing with one more line in the contract, and one staged as the orchestrator's in a product that does not let it
- **WHEN** the step runs for a person
- **THEN** each names the contract

### Requirement: `verification/FR-9171` - an amendment may repeat approved rows

When a change holds an approved contract, the entry rules of `verification/FR-1046` SHALL NOT judge a scenario row of its proposed contract that equals the approved row in id, test and app. Every other row SHALL be judged as before.

#### Scenario: an approved contract test is repeated {#verification/FR-9171/S1}
- **GIVEN** an approved contract with a row whose test lies in `contract/`, and a proposal that repeats it and adds a row under `test/`
- **WHEN** the check runs
- **THEN** it holds no finding

#### Scenario: a changed or new row is judged {#verification/FR-9171/S2}
- **GIVEN** a proposal that moves the approved row to another `contract/` file, and one that adds a new row there
- **WHEN** the check runs
- **THEN** each row is named

### Requirement: `verification/FR-9172` - one approval of several changes is one commit, checked in advance

`mix gatehouse.openspec.approve CHANGE... --commit` SHALL commit every named change it approves in one commit with one run of the commit's gate, and SHALL first commit the proposals of those changes that HEAD lacks. `--check` SHALL also make that commit on a throwaway clone with its hooks on, SHALL print what the gate refuses and exit non-zero, and SHALL leave the working tree, the index and the refs as they were. The hooks of that clone SHALL get the `deps` directory of the tree in `MIX_DEPS_PATH`, not the link the clone holds, and the shadow worktree of a commit gate SHALL get the directory such a link leads to. When the commit is refused, the command SHALL restore the files and the index it changed.

#### Scenario: a gate red for the want of all of them {#verification/FR-9172/S1}
- **GIVEN** three changes, a commit hook that is red until all three contracts are approved, and proposals not committed
- **WHEN** they are approved with `--commit`
- **THEN** one commit holds the three proposals, the next the three contracts, and the hook ran once for the approval

#### Scenario: the dry run names the commit's refusal {#verification/FR-9172/S2}
- **GIVEN** two changes each approvable alone and a commit hook that refuses them together
- **WHEN** they are approved with `--check`
- **THEN** the command exits non-zero with the hook's text

#### Scenario: the dry run leaves nothing {#verification/FR-9172/S3}
- **GIVEN** a working tree with an uncommitted proposal and a staged file
- **WHEN** `--check` ends, green or red
- **THEN** `git status` and `git for-each-ref` read as before

#### Scenario: a refused commit is undone {#verification/FR-9172/S4}
- **GIVEN** a commit hook that is red
- **WHEN** two changes are approved with `--commit`
- **THEN** both proposals are where they were, neither status changed, and a second run after the hook turns green approves both

#### Scenario: the rehearsal reads the dependencies of the tree {#verification/FR-9172/S5}
- **GIVEN** a project with a dependency that has a path dependency of its own, and a commit hook that loads the dependencies with `mix`
- **WHEN** a change is approved with `--check`
- **THEN** the hook passes on the clone, as it does in the tree

#### Scenario: the shadow worktree of a clone {#verification/FR-9172/S6}
- **GIVEN** a checkout whose `deps` is a link
- **WHEN** the commit gate prepares its shadow worktree
- **THEN** `MIX_DEPS_PATH` names the directory the link leads to

### Requirement: `verification/FR-9125` - the backlog pass reports duplicate and stale open changes

`mix gatehouse.openspec.backlog --hygiene` SHALL print each pair of open changes whose names share a leading run of three or more words, or whose related score of one proposal against the other is above the pair threshold, once per pair, and each open change with no commit to its directory and no loop run in 30 days.

#### Scenario: a near-duplicate pair is named once {#verification/FR-9125/S1}
- **GIVEN** open changes `bound-every-gate-wait`, `bound-every-gate-wait-and-say-why` and `name-the-host`
- **WHEN** `mix gatehouse.openspec.backlog --hygiene` runs
- **THEN** it prints the pair of the first two once and no pair with `name-the-host`

### Requirement: `verification/FR-9126` - a fully ticked change no loop runs is archived by rule

Once a day the steward's backlog pass SHALL archive, through the loop's archive commit and the repository's land queue, each open change on main whose every task is ticked, that no live loop runs, and for which `archive_ready` names no reason. A change with a reason, or whose archive fails, SHALL stay open and be listed with the reason in the pass's digest item.

#### Scenario: a ticked change is archived, one with a reason is listed {#verification/FR-9126/S1}
- **GIVEN** two open changes with every task ticked and no loop, the second with an `archive_ready` reason
- **WHEN** the backlog pass runs
- **THEN** the first is archived in one commit and the second stays open, listed with its reason

### Requirement: `verification/FR-12277` - the readonly step judges a path commit by commit

Beside `verification/FR-9121` and `verification/FR-9202`, the `readonly` step SHALL pass a read-only path that the working tree leaves as committed when each first-parent commit since the fork that changed it is either a person's commit that opens the path or an archive commit whose content of the path equals the archive replayed on that commit's parent. One commit that is neither SHALL leave the path refused.

#### Scenario: an archive after a person's approval passes {#verification/FR-12277/S1}
- **GIVEN** a branch where a person's commit changed the `contract.yaml` of change c, and a later commit archived c
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

#### Scenario: an agent's commit before the archive is still refused {#verification/FR-12277/S2}
- **GIVEN** the branch of S1, with the commit before the archive made by an agent
- **WHEN** the readonly step runs as an agent
- **THEN** it reports the `contract.yaml`

#### Scenario: two archives that write one spec pass {#verification/FR-12277/S3}
- **GIVEN** a branch with two archive commits that each write the same living spec
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

### Requirement: `verification/FR-12276` - the tree check judges from the newer base

`mix gatehouse.openspec.tree_check SHA` SHALL take as its base the newer of the points where SHA left the base ref and where it left that ref's upstream, and the upstream's when neither holds the other. A base ref that holds SHA itself SHALL be no base; with no other, every finding counts.

#### Scenario: an old upstream or an old local ref {#verification/FR-12276/S1}
- **GIVEN** a finding on `main` and a clean lane commit on top of it
- **WHEN** either the ref or its upstream is behind that `main`
- **THEN** the check passes, and it fails when both are behind

### Requirement: `verification/FR-12275` - one refusal of an approval names every gap of the draft

`mix gatehouse.openspec.approve` SHALL check a change's metric, contract, proposed contract and forward review together and refuse with the findings of all of them, one `Gatehouse.Refusal` key per gap. A draft without its metric SHALL keep its files as `verification/FR-1380` sets, so no contract is derived into it.

#### Scenario: three gaps, one refusal {#verification/FR-12275/S1}
- **GIVEN** a draft with no `metric:` line, a proposed contract that lists a scenario its spec does not hold, and no forward review
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the one refusal names all three with their fixes

#### Scenario: a missing contract beside a missing metric {#verification/FR-12275/S2}
- **GIVEN** a draft with tasks, no `metric:` line, no contract and no forward review
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the refusal names all three, and no file of the draft has changed

### Requirement: `verification/FR-9159` - the base of a restore action restores a version the row has

For an update action with an argument `version_id` on a resource with a version history (a `has_many` whose destination attribute is `version_source_id`), the derived-example kit SHALL build the generated base by seeding the row, updating it once through one of the resource's update actions, and passing the id of the version that update wrote as `version_id`.

#### Scenario: a restore action passes its generated base {#verification/FR-9159/S1}
- **GIVEN** a resource with a version history and a `restore_version` action that refuses "version not found" when the row has no version with that id
- **WHEN** the kit runs the generated base of `restore_version`
- **THEN** the base answers `:ok`

### Requirement: `verification/FR-9160` - the base seeds only the references an action requires

The derived-example kit SHALL seed a parent row and name it in the generated base's input only for a reference the action requires (listed in `require_attributes`, or on a create an attribute with `allow_nil?: false`, no default and not in `allow_nil_input`, or an argument with `allow_nil?: false`); an optional reference stays unset and is not taken from the draw.

#### Scenario: an optional reference stays unset {#verification/FR-9160/S1}
- **GIVEN** a resource with an optional parent reference and a validation that the parent is in the same store
- **WHEN** the kit builds the generated bases of its create and move actions
- **THEN** neither seeds a parent nor names `parent_id`, and both pass

#### Scenario: a required reference is seeded {#verification/FR-9160/S2}
- **GIVEN** a create action that requires `parent_id` through `require_attributes`
- **WHEN** the kit builds its generated base
- **THEN** it seeds the parent and the store and names their ids in the input

### Requirement: `verification/FR-9161` - a unique row keeps its uuid identity keys whole

`Generator.unique/2` SHALL suffix only the string identity values of a row (`Ash.Type.String`, `Ash.Type.CiString`); a uuid or other non-string identity value stays as drawn.

#### Scenario: a uuid identity key stays a valid uuid {#verification/FR-9161/S1}
- **GIVEN** a resource with the identity `[:tenant_id, :store_id, :code]`, `store_id` a uuid and `code` a string
- **WHEN** a row of it is made unique
- **THEN** `tenant_id` and `store_id` are unchanged and valid uuids, and `code` carries a suffix

### Requirement: `verification/FR-10637` - a batch of archives is replayed in the order that wrote its specs

When the `readonly` step replays more than one archive (`verification/FR-9155`, `verification/FR-9202`), it SHALL take
their order from their deltas and from the specs the diff holds, and not from their names: a change that adds a
requirement, or renames one to a title, before a change that modifies, removes or renames that title; a change that
modifies a requirement before the one that removes or renames it; of the changes that write one requirement, the one
whose text the spec holds last; and changes that added requirements in the order the spec holds those. The order SHALL
decide only which replay is compared: a path whose content differs from the replay SHALL stay a finding.

#### Scenario: a batch of changes open on the base {#verification/FR-10637/S1}
- **GIVEN** read-only `openspec/specs/**` and five changes on the base, archived out of name order: two add a requirement each, two modify one and the same requirement, and one modifies a requirement another of them adds
- **WHEN** the readonly step runs as an agent on the staged batch, and on its commit
- **THEN** it passes both times, and names the spec when one more line of it is changed

#### Scenario: a batch of changes opened on the branch {#verification/FR-10637/S2}
- **GIVEN** the batch of S1, its changes opened by a commit of the branch
- **WHEN** the readonly step runs as an agent on the staged batch, and on its commit
- **THEN** it passes both times, and names the spec when one more line of it is changed

### Requirement: `verification/FR-12281` - the modules only tests reach stay under a ceiling

`Gatehouse.Unwired` SHALL count the compiled modules with a source in `lib/` that no other such module calls or names as a value, and SHALL fail when they outnumber the integer in the file `unwired: [ceiling:]` names, a missing file reading 0. A module of test support SHALL NOT count as a caller. A Mix task, the `Application` module, a protocol implementation and a module that defines a macro SHALL NOT count, nor SHALL a module `unwired: [discovery:]` covers: a string is a glob of source paths, an atom a behaviour the module declares or an attribute it persists. The finding SHALL name each counted module with its file, those whose file the branch changed first. When no compiled module is read, the check SHALL say so and fail nothing.

#### Scenario: only a test calls it {#verification/FR-12281/S1}
- **GIVEN** a compiled sample app with one module that only test support calls, modules another one calls or names, and the ceiling 0
- **WHEN** the check runs
- **THEN** one finding names that module alone, and with the ceiling 1 there is none

#### Scenario: a place of discovery {#verification/FR-12281/S2}
- **GIVEN** the same app with a module that registers itself by a persisted attribute, and the ceiling 1
- **WHEN** the check runs without `discovery:`, with the attribute, and with a glob of its folder
- **THEN** only the first run has a finding, which names that module

#### Scenario: nothing compiled {#verification/FR-12281/S3}
- **GIVEN** a project with no compiled module
- **WHEN** the check runs
- **THEN** it reports that it read none, and the step passes

### Requirement: `verification/FR-12278` - an amendment keeps every key of an approved scenario

Beside the rules of `verification/FR-1212`, the approval of an amended contract SHALL refuse with `approve.narrows`, writing nothing, when an entry of the approved `scenarios:` has a key whose value the proposed entry of the same `id` changes or lacks. The refusal SHALL name the scenario and each such key. A key only the proposed entry has SHALL pass, except `app`.

#### Scenario: a rewritten statement {#verification/FR-12278/S1}
- **GIVEN** an in-progress change whose approved scenario has `what:` and `owner:`, and a proposed contract that keeps its `id`, `test` and `app`, rewrites `what:` and drops `owner:`
- **WHEN** a person approves it again
- **THEN** it is refused with `approve.narrows` naming the scenario, `what:` and `owner:`, and `contract.yaml` and HEAD are as they were

#### Scenario: every key kept {#verification/FR-12278/S2}
- **GIVEN** the same change with a proposed contract that keeps every key and adds a scenario
- **WHEN** a person approves it again
- **THEN** it is approved and `contract.yaml` is the proposed one

### Requirement: `verification/FR-12279` - a proposed tests folder holds a test

When `openspec: [proposed_contract_dir:]` names a path that exists in the change and is a file, or a folder that holds no file, the approval SHALL refuse the change with `approve.proposed_contract` naming the path, writing nothing, whether or not a proposed contract waits.

#### Scenario: an empty folder and a file {#verification/FR-12279/S1}
- **GIVEN** two in-progress changes with a `contract.yaml` and no proposed contract, one with an empty `proposed/contract/`, one where `proposed/contract` is a file
- **WHEN** a person approves each again
- **THEN** each is refused naming `proposed/contract`, and nothing moves

### Requirement: `verification/FR-12280` - an approval commit takes a co-author

`mix gatehouse.openspec.approve` SHALL take `--trailer "Co-Authored-By: VALUE"`, repeatable, and add each to the message of the approval commit after its own trailers. It SHALL refuse with `approve.usage`, before anything is written, a trailer with another key, with no value or of more than one line.

#### Scenario: two co-authors {#verification/FR-12280/S1}
- **GIVEN** a valid draft
- **WHEN** a person approves it with `--commit` and two `--trailer "Co-Authored-By: ..."`
- **THEN** the commit's message holds both lines after `Person:`, and `Approved-By: person` stands

#### Scenario: another key {#verification/FR-12280/S2}
- **GIVEN** a valid draft
- **WHEN** a person approves it with `--trailer "Approved-By: person"`, with the key in lower case, or with a second line in the value
- **THEN** each call is refused, the status stays `draft` and HEAD does not move

### Requirement: `verification/FR-12282` - every kind of status finding ends with a fix line

`mix gatehouse.openspec.status`, with and without `--list`, SHALL end with the fix line of each kind of finding it
printed. A finding in a change's metadata SHALL have a line of its own, and a kind the table has no line for SHALL get
the default line, never an error of the task.

#### Scenario: a finding in the metadata {#verification/FR-12282/S1}
- **GIVEN** a change whose task carries `{hold: }` with no reason
- **WHEN** `mix gatehouse.openspec.status --list` runs
- **THEN** it prints the finding and is refused with the fix line for change metadata

#### Scenario: every kind the check knows {#verification/FR-12282/S2}
- **WHEN** each kind the status check gives, and one it does not know, is asked for its fix line
- **THEN** each has one, and the unknown kind has the default

### Requirement: `verification/FR-12283` - a task plans no module of a declared family by hand

`Gatehouse.OpenSpec.TaskFamilies` SHALL give a finding that names the change, the task and the family for each open task that names a module matching a pattern of `openspec: [task_families:]`, a list of a name and a pattern in which `*` stands for one character or more. It SHALL give none for a module that `lib/` defines where HEAD left the base, for a task that carries `{WORD: FAMILY, REASON}` with that family and a reason, for a ticked task, for a task the base already holds in the same state, and for a change of level `process`. `openspec: [task_family_exit:]` SHALL set WORD, `by hand` by default. A marker inside backticks SHALL NOT count. An empty list SHALL give no finding. When the base cannot be read, the check SHALL say so and block nothing.

#### Scenario: a module of a family planned by hand {#verification/FR-12283/S1}
- **GIVEN** the family `screens` with the pattern `*Live`, and no `Shop.Web.CartLive` in `lib/`
- **WHEN** a branch adds the open task 1.2, which names `Shop.Web.CartLive`
- **THEN** the finding names the change, task 1.2, the module, the family and the marker

#### Scenario: a way out with a reason {#verification/FR-12283/S2}
- **WHEN** the task carries the marker with the family and a reason
- **THEN** there is no finding, and there is one when the reason is empty, the family is another or the marker is in backticks

#### Scenario: what is not judged {#verification/FR-12283/S3}
- **WHEN** the task is ticked, names a module the base defines, stands in a change of level `process`, or is held by the base in the same state
- **THEN** there is no finding

#### Scenario: no family {#verification/FR-12283/S4}
- **WHEN** `task_families:` is empty
- **THEN** the check runs among the OpenSpec checks and gives no finding

### Requirement: `verification/FR-12284` - the ticked tasks without a fault record stay under a ceiling

When `openspec: [unrecorded_ceiling:]` names a file, the `task_ledger` step SHALL count the ticked tasks of every `tasks.md` under the changes, the archive included, that hold neither a line starting with `Fault-injection:` nor a no-behavior marker with a reason. A count above the integer in the file, a missing file reading 0, SHALL be a finding of the step that names both numbers, the file and up to ten of the tasks, those in files the diff touches first; it blocks as the step's other findings do. Every reader of the no-behavior marker SHALL also accept each word `openspec: [no_behavior:]` lists, beside the forms of `spec-process/FR-006`.

#### Scenario: a product's own word {#verification/FR-12284/S1}
- **GIVEN** `no_behavior: ["sans effet"]`
- **WHEN** a ticked task holds `{sans effet: docs only}` and no note
- **THEN** the ledger has no finding for it, and has one when the reason is empty or the setting is absent

#### Scenario: over the ceiling {#verification/FR-12284/S2}
- **GIVEN** a file that holds 2 and an archive with two ticked tasks without a record
- **WHEN** an agent's diff ticks a third one
- **THEN** the step blocks and names 3, 2, the file and that task first

#### Scenario: no ceiling {#verification/FR-12284/S3}
- **WHEN** `unrecorded_ceiling:` is absent
- **THEN** the step counts nothing
