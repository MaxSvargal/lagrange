# lagrange_app usage rules

What an application written by `lagrange_gen` runs on: its Repo's
PostgreSQL extensions, its configuration, clock and port seams, and the
probe and wiring checks the platform runs inside it.

- The application depends on it in every environment, by its copy under
  `vendor/lagrange_app` until the SDK is published.
- Read configuration through `LagrangeApp.Config.get_env/3`, OS variables
  through `LagrangeApp.Env.get/2`, the time through `LagrangeApp.Clock.now/0`
  and a port's implementation through `LagrangeApp.Port.impl/2`. Never call
  `Application.get_env`, `System.get_env` or `DateTime.utc_now` directly in
  application code: the test kit fakes these seams.
- The Repo installs its extensions through
  `LagrangeApp.Extensions.Migration`; do not hand-write `CREATE EXTENSION`.
- `LagrangeApp.Traits` and its modules (author, member, attach, stage
  history) are what the generated traits share at run time. Use them rather
  than restating that logic in a resource.
- `LagrangeApp.Probe.command/0` and `LagrangeApp.Wiring.command/0` are run by
  the platform. An application does not call them from its own code.
- `LazyHTML` and `Phoenix.ConnTest` are optional: list them for tests only.
- A release command (seed, check, any one-off task) starts the product with
  `LagrangeApp.Release.start_offline/2`: Oban in `testing: :manual` and every
  endpoint with `server: false`, so an AshOban cron still configures and no
  queue, plugin or port is taken. Never set Oban `plugins: false` or
  `queues: false` for this.
- Count the migrations a database lacks with
  `LagrangeApp.Release.pending_migrations/1`: one `select` on
  `schema_migrations`, no write, so a read-only role can run it. Never call
  `Ecto.Migrator.migrations/1` for a count: it creates the version table.
  A product with several migration paths names them in
  `config :lagrange_app, LagrangeApp.Release, migration_paths: [...]`.
- A served product answers its health route with
  `LagrangeApp.Health.check/1` through `LagrangeApp.Health.Plug`
  (`forward "/healthz", LagrangeApp.Health.Plug, repo: MyApp.Repo, version: ...`):
  200 only when the repo answers and no migration is pending, else 503 with
  `database_unreachable`, `migrations_pending` or `migrations_unknown`. Call
  `check/1` itself where there is no request. Extra checks (storage, queues)
  go on the product's own readiness route.
- A product that adopts the kit deletes its own copy and keeps a thin
  `Release` for its own commands (tenant creation, migrating as the owner
  role). In RESHER that is about 161 lines, counted 2026-11-14: 77 of
  `lib/resher/release.ex`, 60 of `lib/resher/platform/health.ex` and 24 of
  `lib/resher_web/controllers/health_controller.ex`. Adoption is the
  product's change and is not forced.

## Probe findings

Each finding of `LagrangeApp.Probe` carries `rule` (a stable id from this
table), `expected` (the rule in one sentence), `fix` (one line), `said`
(what the probe saw) and `tried` (the element and the event). A form that
lacks a required input names, in `fix`, the inputs that could stand for it.
The table is `LagrangeApp.Probe.Rule.table/0`; the suite fails when it and
this table differ.

| Rule | Expected | Fix |
| --- | --- | --- |
| `navigation` | every page of the set must be linked from every page's navigation, starting at / | link the page from the shared navigation layout |
| `link_answers` | every link on a page must open a page that answers | point the link at a route the router serves, or add the route |
| `empty_page` | a page must render without error text when nothing has been saved yet | render an empty state when the list is empty instead of reading a missing row |
| `labelled` | every control of a form must have a label a person can read | add a `<label for=...>`, wrap the control in a `<label>`, or give it `aria-label` |
| `not_probed` | a relation is probed only with another owner's row the person may not read | seed a row of another owner so the relation can be probed |
| `form_input` | a create form must render a control for every required input | add an input named after the required input, or rename the input that stands for it |
| `toggle_server_error` | a click on a toggle must answer without a server error | read the server error in the log and fix the toggle's action |
| `delete_server_error` | a click on delete must answer without a server error | read the server error in the log and fix the delete action |
| `submit_server_error` | a submitted form must answer without a server error | read the server error in the log and fix the operation's action |
| `form_served` | every operation must have its form on a page the router serves | draw the form on a served page and bind it with mix lagrange_gen.bind.operation |
| `toggle_saved` | a click on a toggle must save the flipped value | make the toggle submit the row's id and the flipped value |
| `toggle_kept` | a toggled value must still be set after a reload | save the toggle through the operation, not only in the page's state |
| `toggle_served` | every toggle operation must have its control on a page the router serves | draw the toggle's control on a served page and bind it with mix lagrange_gen.bind.operation |
| `delete_removes` | a click on delete must remove the row | make the delete form submit the row's id and remove the row from the page |
| `delete_served` | every delete operation must have its form or button on a page the router serves | draw the delete button on a served page and bind it with mix lagrange_gen.bind.operation |
| `read_scoped` | a read must return only the rows of the person or organization asking | filter the read action by the actor (a policy or a scope on the resource) |
| `row_owned` | every row must belong to someone, so no one can change another's rows | give the resource its owner attribute (visitor, user or organization) and set it on create |
| `row_guarded` | no one may change or delete a row that belongs to someone else | add a policy that authorizes update and destroy only for the row's owner |
| `role_allowed` | a person must not run an operation their role does not allow | add the role check to the operation's policy |
| `plan_granted` | an operation must not run on a plan that does not grant it | gate the operation on the plan's entitlement |
| `framework_text` | a page must never show a framework's error text | show the refusal as a sentence in the form's error place, not the raw error |
| `valid_saved` | a form filled in correctly must be saved | check that the input names match the operation's inputs and that the action accepts them |
| `saved_shown` | after a form is saved, the page must show what was saved | render the saved row on the page the form lands on |
| `invalid_refused` | a form with a blank required input or a value that does not fit must be refused | add allow_nil? false or a constraint to the attribute |
| `refused_stays` | a refused form must stay on its page | render the same page with the errors instead of redirecting |
| `refused_says` | a refused form must say on the page why it was refused | render the operation's errors in the form's error place |
| `refused_keeps` | a refused form must keep what the person typed in its other inputs | set each input's value from the submitted values |
| `unticked_false` | a checkbox left unticked must be saved as false | add a hidden input with value false before the checkbox, under the same name |
| `reload_loads` | the page a form lands on must load again on a reload | redirect to a page a GET serves after the form is saved |
| `saved_kept` | what a form saved must still be shown after a reload | save through the operation and read the rows from the database on load |
| `submit_answers` | a form must answer what was submitted without a fault | read the probe's said text and the log for what the form answered |
| `fault` | the application must answer what the probe did without a fault | read the probe's said text and the log for the fault |

## Acceptance test helpers

What a generated application's acceptance tests use, so a test reads the
same way the probe drives the pages:

- `use MyAppWeb.ConnCase` (built on `LagrangeTestKit.ConnCase`) gives a
  `conn` per test; `use MyApp.DataCase` (on `LagrangeTestKit.DataCase`)
  gives the sandboxed Repo and `errors_on/1`.
- `import PhoenixTest`: `visit/2`, `fill_in/3`, `check/2`, `select/3`,
  `click_button/2`, `click_link/2`, `submit/1`, `assert_has/2,3`,
  `refute_has/2,3` and `assert_path/2`. A label's text finds a control,
  as a person does.
- `LagrangeApp.Probe.findings(:slug)` drives one operation through its
  drawn page and answers `{submitted, findings}`; an operation's test
  asserts the findings are `[]`.
- `LagrangeTestKit.Clock.freeze/1`, `LagrangeTestKit.Config.with_config/2`,
  `LagrangeTestKit.Env.with_env/1` and `LagrangeTestKit.Ports.stub_port/2`
  fake the seams of `LagrangeApp.Clock`, `Config`, `Env` and `Port`.
