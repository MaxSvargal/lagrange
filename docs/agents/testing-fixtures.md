# Fixtures, the sandbox and cleanup

Read this when choosing `async:`, building rows for a test, testing tenant
isolation, starting anything outside the transaction (a container, a
long-lived process), or when a test fails in a way that does not match the
change.

## `async:` and the sandbox

Default to `async: true`. `Axonn.DataCase.setup_sandbox/1` starts the owner
with `shared: not tags[:async]`, so an `async: false` test lends its one
connection to every process it starts (a `Task`, a `GenServer`, an Oban
job), inside the same transaction.

**Spawning is not contention.** Two processes needing to be at the database
at the same instant is. The `:real_schemas` criterion is stated in full in
`data_case.ex`:

* A module earns `@moduletag :real_schemas` only when it asserts on behavior
  needing two or more simultaneous distinct connections: advisory locking,
  transaction isolation, a write conflict one connection would serialise
  away.
* It costs a ~20 ms teardown sweep per test and forces `async: false`.
  `DataCase` raises on `:real_schemas` + `async: true`: the mode and the
  truncate are repo-global.
* Name and shape do not decide it. `AdmissionConcurrencyTest` reads like
  `EventSeqConcurrencyTest` and does not need the tag: its read-to-write
  window is a `Process.sleep/1` outside the connection. (unenforced)

Identity attributes in tests need globally unique values, not
`"test@example.com"`.

**A heavy module shares by declaration, not by `async: false`**
(`testing/FR-027`). `@moduletag shares: [:docker_host]` claims one unit of a
resource before the module's first test and holds it to the last;
`name: n` claims `n`, `name: :exclusive` the whole resource. `Axonn.DataCase`
claims in `setup_all`; a module on `ExUnit.Case` adds
`use Axonn.TestKit.Shares`. The resources and their capacities are
`apps/axonn/test/shares.exs`; `AXONN_TEST_SHARES=docker_host:2` overrides one
run. Set config with `with_config/2`, never `Application.put_env/3`: in an
async module it reaches only the test and the processes it started.

* `docker_host`: containers on the Docker daemon.
* `app_build`: a generated app or a release compiled and booted on the host.
* `pg_cluster`: databases and roles created in the run's cluster.
* `shared_sandbox`, `app_env`: serial only. They name why a module stays
  `async: false`: it needs processes the application started to reach its
  connection, or node state no override reaches.

A `:machine_global` module that stays `async: false` carries
`# Sync: name[, name] -- cause` with declared names (`testing/FR-028`); the
product-tests check refuses any other reason, and `machine_global_sync` in
`test.ceiling` only falls.

## Build fixtures through `Generators`

Build a test's rows through `Axonn.TestSupport.Generators` (`project/1`,
`environment/1`, `thread/1`, `artifact/1`, `deployment/1`,
`domain_registration/1`, `studio_scope/1`). Each goes through the resource's
real create action, takes overrides, and draws unique identities. When no
builder fits, add one to `Generators`, not a `defp` in the test. Call
`Axonn.Studio.create_project/2` or `create_environment/3` directly only when
that call, or its telemetry and rail broadcast, is the subject.

## Tenant isolation is generated

Do not write a test that seeds a row for one tenant and reads, updates or
destroys it as another. `Axonn.Resource.Test.Isolation`
(`packages/axonn_resource/test/support/`, `platform/FR-005` to `FR-007`)
derives those cases from each resource's tenant policy, and
`apps/axonn/test/platform/isolation/` runs them for every configured domain,
async. `CompletenessTest` fails when a tenant-scoped resource has no case or
exception. (check: apps/axonn/test/platform/isolation)

Exceptions live in `Axonn.TestSupport.Isolation.exceptions/0`, each with a
reason, keyed by resource or `{resource, kind}`. Add one only when the kit
cannot judge the resource; write that resource's cross-tenant test by hand.
A hand-written tenancy test that asserts more than the row (a count, an
event, a refusal's shape, a Studio surface) stays.

Run them: `cd apps/axonn && mix test test/platform/isolation`.

## Clean up what escapes the transaction

`on_exit` covers every ending ExUnit controls and none a developer produces:
`System.cmd/3` runs `docker` as a client of a daemon that outlives it, so a
beam killed at the shell leaves the container and its `on_exit` is never
reached. Anything a test creates
outside the transaction needs a sweep at suite start as well as an
`on_exit`. (unenforced)

* **Narrower than the label.** `ex_sandbox.mechanism=docker` also matches a
  developer's own sandboxes. The discriminator is a workspace mount under
  `System.tmp_dir!/0` plus an age floor.
* **It must not fail the run.** A green suite reported as failed because a
  volume could not be removed is worse than the leak. (unenforced)

## Traps

* `Code.eval_file` on a `mix.lock` gives atom keys and a deprecation warning
  per entry. Scan it with `~r/\{:hex,\s*:([a-z_0-9]+),\s*"([^"]+)"/`.
* `test/support/` is compiled only under `MIX_ENV=test`; `lib/` cannot
  reference it.
* `mix prepush` recurses the umbrella and `apps/axonn`'s helper leaves the
  pool in `:manual`. A later app's helper seeding on a connection it does
  not own raises `DBConnection.OwnershipError` before `ExUnit.start/1`, so
  that app's tests never ran under the gate. Set `:auto` around a seed and
  put the mode back. (unenforced)
* Test support that stands in for a pipeline step must do what the step
  does (`ReferenceReady` opens a designer stage create-or-resume, as the
  worker does). (unenforced)
* A production tag, image name or route used as an arbitrary test string
  makes `git grep` report a pin that nothing pins.
* An `apps/axonn_web` failure that names a different module every run moves
  with host load. Its two shapes were a `whenTrue` timeout reading `probe
  mutations: 0` and a submit refused for `:no_conversation`; raising
  `await_page/4`'s patience does not help.

  ⚠️ Load is why those failures move, never why they happen. The mechanism
  was a process outliving its test mid-query when the sandbox owner exits
  (`owner #PID<...> exited`): `Studio.Workspace.Watcher`. Fixed by
  `Axonn.DataCase.drain_long_lived_readers/0` and
  `Axonn.Engine.Checks.owner_of/3`. Run the module alone before believing
  it; a repeatable red module is evidence of a real defect, not of load.
  (unenforced)
* A long-lived process that reads the database is a teardown obligation: add
  it to `Axonn.DataCase.drain_long_lived_readers/0`, which must stay public
  because `AxonnWeb.BrowserCase` runs its own `start_owner!/2` and never
  passes through `DataCase.setup_sandbox/1`. (unenforced)
* Terminating those children is scoped to orphans, read from outside with
  `Process.info(pid, :monitors)`. The supervisors are node-global and
  `async: true` modules run side by side, so an unconditional per-test
  terminate reaches into another test; a git-wedged watcher never answers a
  `GenServer.call`. The unconditional stop lives in `sweep!/0` alone, after
  `refuse_async!/1` has forced `async: false`. (unenforced)
* `Axonn.Design.Variant.Recorder` is a boot singleton and holds one sandbox
  allowance at most: the caller's `$callers` chain travels with `record/2`,
  `record_revision/2` and `resume/2` and is reinstated around the write; a
  chunk uses the chain kept on its entry at subscribe time.
* `mix test --only playwright` un-excludes `:integration_cli` as well, and
  `--exclude integration_cli` does not stop it: an `include` that matches
  overrides every `exclude`. `Axonn.Engine.Roles.Model.Delegated.Cli`
  refuses to launch the default command in `MIX_ENV=test` unless
  `AXONN_INTEGRATION_CLI=1` (graded by
  `delegated_untiered_launch_test.exs`), so the CLI modules fail loudly
  instead of spending. To run the tier, export `CLAUDE_CODE_OAUTH_TOKEN` and
  use `AXONN_INTEGRATION_CLI=1 mix test --only integration_cli`.
