# Fixtures, the sandbox and cleanup

## `async:` and the sandbox

Default to `async: true`. `setup_sandbox/1` (`use
LagrangeTestKit.DataCase`) starts the sandbox owner, then the test's owner
(`LagrangeTestKit.Owner`, `testing/FR-029`). A process the test reaches, a
carried Oban job or singleton message included, finds it through
`Lagrange.Owner.lookup/0` and reads the test's rows and `with_config/2`
values; the owner drains or stops it at the end. A named store, `put_env` or FSEvents subscription needs `async: false`.

**Spawning is not contention;** two processes at the database at once is.
`:real_schemas` is defined in `data_case.ex`:

* A module earns `@moduletag :real_schemas` only when it asserts behavior
  needing two or more simultaneous connections: advisory locking, transaction
  isolation, a write conflict one connection would serialise away.
* It costs a ~20 ms teardown sweep per test; `DataCase` raises on it with
  `async: true` (the mode and truncate are repo-global).
* A `Process.sleep/1` read-to-write window outside the connection needs no tag.

Identity attributes need globally unique values.

**A heavy module shares by declaration, not `async: false`**
(`testing/FR-027`). `@moduletag shares: [:docker_host]` holds a resource
for the module (`name: n`, `name: :exclusive`); an `ExUnit.Case` module
adds `use LagrangeTestKit.Shares`. Resources: `test/shares.exs`, which the
package's `mix.exs` lists in `test_ignore_filters` (else the loader warns and
the lane, compiled with `--warnings-as-errors`, fails).
Use `with_config/2`, never `put_env/3`. A `:machine_global` module left `async: false` carries `# Sync: name -- cause` (`testing/FR-028`). (unenforced)

Wait with `listen/1` and `assert_event/3` (`LagrangeTestKit.Events`), not a
poll (the `test.ceiling` `polls` row caps them). (unenforced)

A view's timed redraw goes through `LagrangeWeb.Shell.Redraw.schedule/3`: set
`with_config(:lagrange_web_kit, redraw: :manual)`, wait with
`assert_event([:lagrange, :web, :redraw, :scheduled], _)`, fire with
a product's `RedrawTest.fire/2`; never `:sys.get_state` a view.
(check: source_rules)

Admin screens seed their state with `Generators.CaptureStates.capture_in/2`
and `RunStates.run_in/2`. (unenforced)

## Build fixtures through `Generators`

Build a test's rows through the generators:
`Lagrange.Platform.TestSupport.Generators.*` (`packages/lagrange_kernel`),
`Lagrange.Engine.Test.Generators` and `Lagrange.Hosting.Test.Generators`. Each
goes through the resource's real create action, takes overrides, and draws
unique identities.
When none fits, add one to a generator module, not a `defp`. Call a create
interface directly only as the subject.

A test needing only rows names them: `given: [:run]` or
`given: [deployment: :live]`. Each package registers its names under its
`lagrange_given` app env (`testing/FR-310`): the engine `:project`, `:thread`
and `:run`; hosting `:project`, `:environment` and `:deployment` (`:building`,
`:live`, `:failed`). A package's name overrides its dependencies', a
product's `config :lagrange_kernel, Lagrange.TestKit.Context, names:` both.

A test that provisions a sandbox stands in `Lagrange.Hosting.Test.Mechanism`
(`testing/FR-311`): `Mechanism.install(:healthy, stack: :recording)` or
`given: [:sandbox]` (`sandbox: :failing`, `sandbox: :healing`). Its state belongs to the test
process, so the test stays `async: true`. Assert on
`Mechanism.last(:provision)` or `Mechanism.calls/1`; fail a call with
`Mechanism.fail_next/2`.

A package test that runs a pipeline runs the fixture product,
`Lagrange.Engine.Test.FixtureProduct` (`testing/FR-312`): two roles, a gate,
a check, an artifact type and the routes `:report`, `:signing` and `:imported`
(parked). Hosting registers it alone: `given: [:run]` takes `:report`.

## Tenant isolation is generated

Do not write a test that seeds a row for one tenant and touches it as another. `Lagrange.Resource.Test.Isolation`
(`packages/lagrange_resource/test/support/`, `platform/FR-005`-`007`)
derives those cases from each resource's tenant policy;
`packages/lagrange_billing/test/platform/isolation/` runs them. (unenforced)

Exceptions live in `Lagrange.Platform.TestSupport.Isolation.exceptions/0`,
each with a reason, keyed by resource or `{resource, kind}`. Add one only when the kit
cannot judge the resource, and write its test by hand.

## Composed generated apps

Build a generated app once per module (`testing/FR-043`). `Lagrange.TestKit.GeneratedApp.hold_workspace!/3` in
`setup_all` holds a workspace; `ws.probe.(edit)` probes an edited copy and
restores it. A product's catalog has one composed app per run
(its test support's `Composition.catalog!/0`).
An item's contribution is checked in-process (`contribution/1`, `check/2`
against its `declared/1` routes, resources and files); its own suite runs
only when its sources changed since it last passed (`unpassed/0`). A new
catalog item gets a `declared/1` entry.

## Declared test state

A test declares what it changes, and the kit undoes it (`testing/FR-039`):

* `@tag config: [app: %{Key => value}]` reads through the per-test override;
  `without_config/2` reads a key as unset.
* `@tag :tmp_dir` gives a directory removed at exit.
* `@tag telemetry: [[:event, :name]]` sends `{:telemetry, event, measurements,
  metadata}` to the test and detaches at exit; no `:telemetry.detach` in an `on_exit`.
* A key the per-test override cannot reach (Swoosh, an endpoint, a payments
  SDK) uses `LagrangeTestKit.State.global_config/2` in a serial test; it
  restores at exit and raises in an async module. A serial test calling code
  that writes keys it does not name uses `hold_global_config/0`, which puts back
  what changed and deletes what was added.
* An OS variable is `@tag env: %{"NAME" => "value"}` or `with_env/1`
  (`LagrangeTestKit.Env`, `testing/FR-049`); `nil` reads as unset. Code reads it with `Lagrange.Env.get/1`, a child process through
  `env: Lagrange.Env.child()`. The node's environment is never written, so the
  module stays async. (check: test_put_env)
* A test that must hold no model credential sets `with_config(:lagrange_model_access,
  [{Lagrange.ModelAccess.Credentials, Lagrange.ModelAccess.Credentials.None}])`,
  whatever the shell exports. (unenforced)

`Ops.TestPutEnv` in `precommit` fails on `Application.put_env` or `put_all_env` in a touched
test file of an app or package that reads `Lagrange.Config`, and on
`System.put_env` or `System.delete_env` in a touched test file or support
module. The only OS env writes left are the run's own setup
(`test_helper.exs`, the product's test container task) and the serial tests of a config
file read with `Config.Reader`. (check: test_put_env)

## Races are derived

A `RequireState` transition gets its one-winner test from
`use Lagrange.Resource.Test.Transitions, resource: R, seed: {M, :f}`: eight
callers from the guarded state, one success, the rest refused naming the state
(`testing/FR-038`). A trigger raced against a decision is `race(:expire,
:decide, one_winner: true, run: {Pipeline, prompt})` in an
`Lagrange.Engine.Test.Case` module. Write a race by hand only when it asserts more than the winner.

## Clean up what escapes the transaction

`on_exit` misses a beam killed at the shell. Anything a test creates outside
the transaction (a `docker` container, whose daemon outlives the beam) needs a
sweep at suite start as well as an `on_exit`.

* **Remove only what a run can prove its own.** `ex_sandbox.mechanism=docker`
  also matches a developer's sandboxes, a concurrent run's and another
  worktree's. Before creating a thing, write its name under the worktree's
  build path, keyed by the run's OS pid, and take it only once that pid is gone
  (`Lagrange.Hosting.Suite.RunMark`). (unenforced)
* **It must not fail the run:** a red suite is worse than the leak.
  (unenforced)

## Traps

* Spawn once per subject (`testing/FR-052`): a git repo cloned from a
  template, a mix task under `Mix.Shell.Process`, a scripted agent CLI.
* `Code.eval_file` on a `mix.lock` warns per entry. Scan it with `~r/\{:hex,\s*:([a-z_0-9]+),\s*"([^"]+)"/`.
* `test/support/` compiles only under `MIX_ENV=test`; `lib/` cannot reference it.
* A production tag, image name or route used as an arbitrary test string
  makes `git grep` report a pin nothing pins.
* A web suite failure naming a new module each run is load; a module red
  alone is a real defect.
* Test support for a pipeline step does what the step does.
* A long-lived reader calls `Lagrange.Owner.adopt(carried, drain: module)`;
  the owner calls `module.drain(owner)` at the test's end, and stops what
  registered under it or carries it in `$callers`.
* `mix test --only playwright` un-excludes `:integration_cli` too: an
  `include` overrides every `exclude`. `Lagrange.ModelAccess.Cli.Stream`
  refuses the default command in `MIX_ENV=test` unless
  `LAGRANGE_INTEGRATION_CLI=1`; the tier also needs `CLAUDE_CODE_OAUTH_TOKEN`.
