# Fixtures, the sandbox and cleanup

## `async:` and the sandbox

Default to `async: true`. `setup_sandbox/1`, from `use
LagrangeTestKit.DataCase`, starts the
sandbox owner, then the test's owner (`LagrangeTestKit.Owner`,
`testing/FR-029`). A process the test reaches, a carried Oban job or
singleton message included, finds it through `Lagrange.Owner.lookup/0` and
reads the test's rows and `with_config/2` values; at the end the owner
drains or stops it. A named store, `put_env` or FSEvents subscription still
needs `async: false`.

**Spawning is not contention;** two processes at the database at the same
instant is. The `:real_schemas` criterion is in `data_case.ex`:

* A module earns `@moduletag :real_schemas` only when it asserts on behavior
  needing two or more simultaneous distinct connections: advisory locking,
  transaction isolation, a write conflict one connection would serialise
  away.
* It costs a ~20 ms teardown sweep per test; `DataCase` raises on it with
  `async: true` (the mode and the truncate are repo-global).
* A read-to-write window that is a `Process.sleep/1` outside the connection
  (`AdmissionConcurrencyTest`) needs no tag.

Identity attributes in tests need globally unique values, not
`"test@example.com"`.

**A heavy module shares by declaration, not `async: false`**
(`testing/FR-027`). `@moduletag shares: [:docker_host]` holds a resource
for the module (`name: n`, `name: :exclusive`); an `ExUnit.Case` module
adds `use LagrangeTestKit.Shares`. Resources: each package's `test/shares.exs`.
Set config with `with_config/2`, never `Application.put_env/3`. A
`:machine_global` module left `async: false`
carries `# Sync: name -- cause` (`testing/FR-028`). (unenforced)

Wait with `listen/1` and `assert_event/3` (`LagrangeTestKit.Events`), not a
poll: the `test.ceiling` `polls` row caps those. (unenforced)

A view's timed redraw goes through `LagrangeWeb.Shell.Redraw.schedule/3`: set
`with_config(:lagrange_web_kit, redraw: :manual)`, wait with
`assert_event([:lagrange, :web, :redraw, :scheduled], _)`, fire with
a product's `RedrawTest.fire/2`; never `:sys.get_state` or trace a view.
(check: source_rules)

Admin screens seed their state with `Generators.CaptureStates.capture_in/2`
and `RunStates.run_in/2`; walk the actions only when one is the subject.
(unenforced)

## Build fixtures through `Generators`

Build a test's rows through the generators:
`Lagrange.Platform.TestSupport.Generators.*` (`packages/lagrange_kernel`),
`Lagrange.Engine.Test.Generators` (projects, threads, runs, stages) and
`Lagrange.Hosting.Test.Generators` (projects, environments, artifacts,
deployments), shipped in the packages' `lib/lagrange/test_kit/`. Each goes
through the resource's real create action, takes overrides, and draws unique
identities. When none fits, add one to a generator module, not a `defp`.
Call a create interface directly only as the subject.

A test that only needs the rows names them: `@tag given: [:run]` or
`given: [deployment: :live]`. Each package registers its names under its
`lagrange_given` app env (`testing/FR-310`): the engine `:project`, `:thread`
and `:run`; hosting `:project`, `:environment` and `:deployment` (`:building`,
`:live`, `:failed`). A package's name overrides the packages it depends on,
and a product's `config :lagrange_kernel, Lagrange.TestKit.Context, names:`
overrides both.

A test that provisions a sandbox stands the mechanism in with
`Lagrange.Hosting.Test.Mechanism` (`testing/FR-311`): `Mechanism.install(:healthy, stack: :recording)` or `given: [:sandbox]`
(`sandbox: :failing`, `sandbox: :healing`). Its state belongs to the test
process and its callers, so the test stays `async: true`. Assert on
`Mechanism.last(:provision)` or `Mechanism.calls/1`, and fail one call with
`Mechanism.fail_next/2`.

A package test that runs a pipeline runs the fixture product,
`Lagrange.Engine.Test.FixtureProduct` (`testing/FR-312`): two roles, a gate,
a check, an artifact type and the routes `:report`, `:signing` (starting at
the signer) and `:imported` (parked). Hosting's test config registers it
alone, so `given: [:run]` there takes `:report`.

## Tenant isolation is generated

Do not write a test that seeds a row for one tenant and reads, updates or
destroys it as another. `Lagrange.Resource.Test.Isolation`
(`packages/lagrange_resource/test/support/`, `platform/FR-005`-`007`)
derives those cases from each resource's tenant policy;
`packages/lagrange_billing/test/platform/isolation/` runs them for every
platform domain, async. (unenforced)

Exceptions live in `Lagrange.Platform.TestSupport.Isolation.exceptions/0`, each with a
reason, keyed by resource or `{resource, kind}`. Add one only when the kit
cannot judge the resource, and write its cross-tenant test by hand. A
hand-written test that asserts more than the row stays.

## Composed generated apps

Build a generated app once per module, not once per test
(`testing/FR-043`). `Lagrange.TestKit.GeneratedApp.hold_workspace!/3` in `setup_all`
holds a workspace until the module exits; a test edits it and `ws.probe.(edit)`
probes an edited copy and restores it. A product's catalog has one composed
app per run, with every item installed
(`Axonn.TestSupport.Composition.catalog!/0` in the Axonn product).
An item's contribution is checked in-process (`contribution/1`, `check/2`
against its `declared/1` routes, resources and files), and its own suite
runs only when its sources changed since it last passed (`unpassed/0`).
A new catalog item gets a `declared/1` entry.

## Declared test state

A test declares what it changes, and the kit undoes it (`testing/FR-039`):

* `@tag config: [app: %{Key => value}]` reads through the per-test
  override, so an async module sees its own value. `without_config/2`
  reads a key as unset.
* `@tag :tmp_dir` gives a directory removed at exit; no `File.rm_rf` in an
  `on_exit`.
* `@tag telemetry: [[:event, :name]]` attaches a handler that sends
  `{:telemetry, event, measurements, metadata}` to the test and detaches at
  exit; no `:telemetry.detach` in an `on_exit`.
* A framework or third-party key the per-test override cannot reach
  (Swoosh, an endpoint, a payments SDK) uses
  `LagrangeTestKit.State.global_config/2` in a serial test, which restores it
  at exit and raises in an async module.
* An OS environment variable is `@tag env: %{"NAME" => "value"}` or
  `with_env/1` (`LagrangeTestKit.Env`, `testing/FR-049`); `nil` reads as
  unset. Code reads it with `Lagrange.Env.get/1`, and a child process gets it
  through `env: Lagrange.Env.child()`. The node's environment is never written,
  so the module stays async. (check: test_put_env)
* A model credential goes through `Lagrange.ModelAccess.Credentials`; a test
  that must hold none sets `with_config(:lagrange_model_access,
  [{Lagrange.ModelAccess.Credentials, Lagrange.ModelAccess.Credentials.None}])`,
  whatever the shell exported. (unenforced)

`Ops.TestPutEnv` in `precommit` fails on `Application.put_env` in a touched
test file of an app or package that reads `Lagrange.Config`, and on
`System.put_env` or `System.delete_env` in a touched test file or test
support module, naming the file, the line and the declaration. The only OS
env writes left are the run's own setup (`test_helper.exs`,
`axonn.test.container`) and the serial tests whose subject is a config file
evaluated with `Config.Reader`, listed in the step. (check: test_put_env)

## Races are derived

A resource transition guarded by `RequireState` gets its one-winner test
from `use Lagrange.Resource.Test.Transitions, resource: R, seed: {M, :f}`: one
test per guarded action, eight callers from the guarded state, one
success and the rest refused naming the state (`testing/FR-038`). A trigger
raced against a decision is `race(:expire, :decide, one_winner: true, run:
{Pipeline, prompt})` in an `Lagrange.Engine.Test.Case` module. Write a race by
hand only when it asserts more than the winner.

## Clean up what escapes the transaction

`on_exit` covers every ending ExUnit controls, not a beam killed at the shell:
`docker` is a client of a daemon that outlives it. Anything a test creates
outside the transaction needs a sweep at suite start as well as an `on_exit`.

* **Narrower than the label.** `ex_sandbox.mechanism=docker` also matches a
  developer's sandboxes; use a mount under `System.tmp_dir!/0` plus an age floor.
* **It must not fail the run:** a red suite over an unremovable volume is worse
  than the leak.
  (unenforced)

## Traps

* Spawn once per subject (`testing/FR-052`): a git repository cloned from a
  template, a mix task under `Mix.Shell.Process`, the agent CLI as a scripted
  stand-in.
* `Code.eval_file` on a `mix.lock` gives atom keys and a deprecation warning
  per entry. Scan it with `~r/\{:hex,\s*:([a-z_0-9]+),\s*"([^"]+)"/`.
* `test/support/` is compiled only under `MIX_ENV=test`; `lib/` cannot
  reference it.
* Test support for a pipeline step does what the step does
  (`ReferenceReady` opens a designer stage create-or-resume).
* A production tag, image name or route used as an arbitrary test string
  makes `git grep` report a pin that nothing pins.
* A web suite's failure naming a new module each run moves with load
  (a process outliving its test mid-query); a module red alone is a real
  defect.
* A long-lived reader calls `Lagrange.Owner.adopt(carried, drain: module)`;
  the owner calls `module.drain(owner)` at the test's end.
* The owner stops what registered under it or carries it in `$callers`.
* `mix test --only playwright` un-excludes `:integration_cli` too: an
  `include` overrides every `exclude`. `Lagrange.ModelAccess.Cli.Stream`
  refuses the default command in `MIX_ENV=test` unless `LAGRANGE_INTEGRATION_CLI=1`; the tier
  also needs `CLAUDE_CODE_OAUTH_TOKEN`.
