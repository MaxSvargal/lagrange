# Fixtures, the sandbox and cleanup

## `async:` and the sandbox

Default to `async: true`. `Axonn.DataCase.setup_sandbox/1` starts the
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
adds `use LagrangeTestKit.Shares`. Resources: `apps/axonn/test/shares.exs`.
Set config with `with_config/2`, never `Application.put_env/3`; the Studio world is `AxonnWeb.TestSupport.StudioWorld`, compiled, and binds the design stream per test. A `:machine_global` module left `async: false`
carries `# Sync: name -- cause` (`testing/FR-028`). (check: product_tests)

Wait with `listen/1` and `assert_event/3` (`LagrangeTestKit.Events`), not a
poll: the `test.ceiling` `polls` row caps those. (check: product_tests)

A view's timed redraw goes through `LagrangeWeb.Shell.Redraw.schedule/3`: set
`with_config(:lagrange_web_kit, redraw: :manual)`, wait with
`assert_event([:lagrange, :web, :redraw, :scheduled], _)`, fire with
`AxonnWeb.RedrawTest.fire/2`; never `:sys.get_state` or trace a view.
(check: source_rules)

Admin screens seed their state with `Generators.CaptureStates.capture_in/2`
and `RunStates.run_in/2`; walk the actions only when one is the subject.
(unenforced)

## Build fixtures through `Generators`

Build a test's rows through `Axonn.TestSupport.Generators` (`project/1`,
`environment/1`, `thread/1`, `artifact/1`, `deployment/1`,
`domain_registration/1`, `studio_scope/1`). Each goes through the resource's
real create action, takes overrides, and draws unique identities. When none
fits, add one to `Generators`, not a `defp`. Call
`Axonn.Studio.create_project/2` or `create_environment/3` only as the subject.

## Tenant isolation is generated

Do not write a test that seeds a row for one tenant and reads, updates or
destroys it as another. `Lagrange.Resource.Test.Isolation`
(`packages/lagrange_resource/test/support/`, `platform/FR-005`-`007`)
derives those cases from each resource's tenant policy;
`apps/axonn/test/platform/isolation/` runs them for every domain, async. `CompletenessTest` fails when a tenant-scoped resource has no case or
exception. (check: apps/axonn/test/platform/isolation)

Exceptions live in `Axonn.TestSupport.Isolation.exceptions/0`, each with a
reason, keyed by resource or `{resource, kind}`. Add one only when the kit
cannot judge the resource, and write its cross-tenant test by hand. A
hand-written test that asserts more than the row stays.

## Composed generated apps

Build a generated app once per module, not once per test
(`testing/FR-043`). `MaterializedApp.hold_workspace!/3` in `setup_all`
holds a workspace until the module exits; a test edits it and `ws.probe.(edit)`
probes an edited copy and restores it. The catalog has one composed app per
run, `Axonn.TestSupport.Composition.catalog!/0`, with every item installed.
An item's contribution is checked in-process (`contribution/1`, `check/2`
against its `declared/1` routes, resources and files), and its own suite
runs only when its sources changed since it last passed (`unpassed/0`).
A new catalog item gets a `declared/1` entry.

## Capture fixtures

`Axonn.TestSupport.CaptureFixture` holds recorded captures of the loopback
site in `test/fixtures/captures/<site>/` (`testing/FR-044`). A capture rule
test reads one, plain-tier and async, with no capture of its own. `check/2` fails a
fixture recorded from other inputs (`capture.mjs`, `snapshot.ex`,
`motion.ex`, the site), naming the task to record it again:
`mix axonn.capture.record_fixture <site>` (real browser; needs Docker).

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
  whatever the shell exported. (check: apps/axonn/test/eval/golden_set_offline_test.exs)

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
  (check: apps/axonn/test/mix/tasks/axonn_test_container_volumes_test.exs:69)

## Traps

* Spawn once per subject (`testing/FR-052`): a git repository through
  `Axonn.TestSupport.GitTemplate`, a mix task under `Mix.Shell.Process`, the
  agent CLI as `Axonn.TestSupport.ScriptedCli`.
* `Code.eval_file` on a `mix.lock` gives atom keys and a deprecation warning
  per entry. Scan it with `~r/\{:hex,\s*:([a-z_0-9]+),\s*"([^"]+)"/`.
* `test/support/` is compiled only under `MIX_ENV=test`; `lib/` cannot
  reference it.
* `mix prepush` recurses the umbrella and `apps/axonn`'s helper leaves the pool
  in `:manual`; a later app's seed raises `DBConnection.OwnershipError` before
  `ExUnit.start/1` and none of its tests run. Set `:auto` around a seed and
  restore.
* Test support for a pipeline step does what the step does
  (`ReferenceReady` opens a designer stage create-or-resume).
* A production tag, image name or route used as an arbitrary test string
  makes `git grep` report a pin that nothing pins.
* An `apps/axonn_web` failure naming a new module each run moves with load
  (a process outliving its test mid-query); a module red alone is a real
  defect.
* A long-lived reader calls `Lagrange.Owner.adopt(carried, drain: module)`;
  the owner calls `module.drain(owner)` at the test's end.
* The owner stops what registered under it or carries it in `$callers`.
  (check: apps/axonn/test/promoted/carry_the_test_owner_through_every_process/owner_test.exs)
* `Axonn.Design.Variant.Recorder` is a boot singleton holding one sandbox
  allowance at most: the caller's `$callers` chain travels with `record/2`,
  `record_revision/2` and `resume/2`; a chunk uses the chain kept at
  subscribe time.
* `mix test --only playwright` un-excludes `:integration_cli` too: an
  `include` overrides every `exclude`. `Delegated.Cli` refuses the default
  command in `MIX_ENV=test` unless `AXONN_INTEGRATION_CLI=1`; to run the tier,
  export `CLAUDE_CODE_OAUTH_TOKEN` and `AXONN_INTEGRATION_CLI=1`.
