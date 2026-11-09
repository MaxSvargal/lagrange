## Context

`openspec/config.yaml` already says it: flake is a defect in the test,
so wait on a state predicate, never on a sleep or a retry. The lanes
reran instead because the cause shows up only under the full suite's
load, and a lane has one session to spend. This change pays that debt
once. It also closes the two holes that let it build up: test files
that compile with warnings, and a scenario graded through a helper
instead of the path a user takes.

## Decisions

### D1. The oracle of a flake fix is the whole package suite, repeated

Run alone, the engine three pass 15 times out of 15 (MEASURED
2026-11-05), so a fix proven on the test alone proves nothing. Each fix
is proven by `mix test --repeat-until-failure 20` over the whole
package, run from the package directory with the shared `deps`. The
seed that failed first goes into the task's fault-injection record.
Likely causes, to be confirmed per test: wall-clock comparisons near a
boundary, which should take an injected `now`; sweeps that see other
tests' rows, which should be scoped to the test's tenant or ids; and
the boot task that runs outside the sandbox, which should be allowed
to the test's owner or not started in tests.

### D2. Test files compile as strictly as `lib`

The gate's test lanes (`Ops.Lanes`) pass `--warnings-as-errors` to
`mix test`. A warning in a test file then fails the lane that compiles
it, naming file and line, the same way the compile step treats `lib`.
The flag is `Ops.Lanes.compiled/1`'s answer, which the lane runner
appends to every lane's `mix test`. `Gatehouse.Tests.Lanes` retries a
lane's failed tests alone; that retry would pass a lane on its tests'
result while a warning in another file stood, so the retry carries the
same flag and is skipped once the log holds a compiler warning.

### D3. Identity options have one reader

`engine/FR-573` grades the path a user takes: a run admitted from a
flow that declares no identity options, compared with a run of the
same flow that declares both defaults. The comparison is differential,
so the test does not need to know what the defaults do downstream. A
source rule in the gate (`ops/lib/gates/source_rules/`) reports
any read of `conversation` or `capacity` options through
`Spark.Dsl.Extension.get_opt/4` or `get_entities/2` outside
`Lagrange.Engine.Pipeline.Info`.

### D4. A wall-clock bound is a benchmark, on its own tier

A bound in milliseconds grades the machine as much as the code. At load
average 50 the gatehouse walk took 1.7 s against a 1 s bound and the
engine's quiet-tenant claim 552 ms against 500 ms (MEASURED 2026-11-05),
with nothing wrong. Widening the bound passes until the next spike, and
deleting it drops a claim the spec makes. So each such assertion moves
to a test tagged `:benchmark`, a generic tier in the kit's `tiers.exs`
that is off unless `LAGRANGE_BENCHMARK=1`, and `ops/tiers.exs` gives it
a `mix test.live` lane over the two suites that hold one. The unit test
keeps an oracle that does not depend on load: the walk's exact listing
(a walk that followed the link lists `tmp/loop/...`), and the quiet
tenant's admission (a shared counter refuses it). Inside the SQL
sandbox the claim's wait is the shared connection's queue, so the
timing measures queueing rather than row locks; the benchmark keeps it
as the spec's stated shape, a wait orders out, not percentages.

### D5. The JSON step's stdout is kept by an alias, not by the task

Before Mix can load a task a path dependency defines, it runs
`deps.loadpaths`, which compiles stale dependencies and prints
`==> muontrap` and elixir_make's lines to stdout. Nothing inside
`mix gatehouse.step` runs early enough to capture that. An alias of the
same name runs first: `Gatehouse.StepAlias` (in
`packages/gatehouse/priv/mix/step_alias.exs`, so a host project
requires one file) runs `deps.loadpaths` with the group leader set to
`:standard_error`, then the real task. The compile still shows, on
stderr.

### D6. Causes of the engine flakes

- `stage_lease_test.exs`: the test config's 300 ms lease window, sized
  for the runner tests, ran out between two steps of the model test on
  a loaded machine, and the model, which knows only the operations,
  disagreed with the row. The module sets an hour-long window through
  `with_config/2`; only `lapse/1` ends a lease there.
- `compaction_pass_log_test.exs`: the pass archives every tenant's idle
  runs, so a run a committing test ended mid-pass changed its count. It
  runs synchronously under `# Sync: node_global`.
- `agent_run_stranded_test.exs`: two short transactions awaited with a
  5 s deadline; under load the deadline, not the code, failed. They are
  awaited with `:infinity`, bounded by the test's own timeout.
- The boot task `Lagrange.Engine.Flow.Resume` read outside every
  sandbox at boot (`DBConnection.OwnershipError`). `Kernel.suite/0` sets
  `resume_interrupted_steps?: false`, as model access's suite does.
- `slot_nodes_test.exs`: `:peer.call/4`'s default 5 s timeout fired on
  a loaded peer boot; calls take `:infinity`, and only the two relay
  tests boot peers.

### D7. Two causes in the test kit, seen in every package

- A module first called inside a test is loaded through the node's one
  code server, queued behind every other test's first calls; under load
  that queue outlasted the 60 s timeout (`AtRunEndTest`, the kernel's
  14 timeouts in a baseline run). `LagrangeTestKit.start/1` loads every
  module of the loaded applications, in parallel, before `ExUnit.start`
  (MEASURED 2026-11-05: 7894 modules, 5 s at load average 55).
- `LagrangeTestKit.Database.deleted?/2`, the committing tests' cleanup,
  waits on rows another test's open sandbox transaction has locked. The
  repo's 15 s deadline failed the cleanup under load (`tcp recv:
  closed`, seed 521052) though nothing was wrong; the query runs with
  no deadline, bounded by the test's.

### D8. A package suite needs an absolute `MIX_DEPS_PATH`

`packages/lagrange_hosting`'s suite failed in a lane worktree with
`Unchecked dependencies for environment test: * elixir_make (Hex
package) the dependency is not available`. The cause is the documented
`MIX_DEPS_PATH=../../deps`: Mix expands the variable from the directory
of the project it is loading, and `muontrap` is the path dependency
`packages/vendor/muontrap`, one level deeper than a package, so its
`elixir_make` resolved to `packages/deps/elixir_make`. The gate's lanes
already pass an absolute path (`Ops.Lanes.suite_env/1`); the README and
`docs/agents/testing.md` now say `MIX_DEPS_PATH=$PWD/../../deps` and why.

### D9. Which flows `engine/FR-573/S1` grades

`engine/FR-562` gives a flow declared with `flow do step ... end` and no
model step the defaults of a process: no conversation and no tenant
slot, set by the `ProcessDefaults` transformer. Such a flow never reaches
`Info`'s `true` defaults, so `engine/FR-573/S1` cannot hold for it, and
both requirements stay true only if S1 grades the other declaration form:
roles and stages under `use Lagrange.Engine.Flow`, with no model step.
That is the form whose identity options only `Info` defaults. The
fixtures (`test/support/fixtures/identity_flows.ex`) are two such flows
built from one macro, differing only in `conversation(true)` and
`capacity(holds_tenant_slot?: true)`; their role is `shared?: true`
because the registry refuses one role name declared by two flows. The
test reads no `Info`: it compares the refusal of a run with no thread,
the claim, the slot flag and the tenant's active runs while running,
and the same after the end.

### D10. The identity-options rule is a plain source rule

`Ops.Gates.SourceRules.IdentityOptions` uses `Gatehouse.SourceRules`
like the other rules, not Credo, so it survives a change to how the
gate runs Credo. It parses each file and reports a `get_opt` or
`get_entities` call, remote or imported, whose path or option names
`conversation`, `capacity` or `holds_tenant_slot?`; prose and comments
are not calls. The module named `Lagrange.Engine.Pipeline.Info` is
skipped by its name. `Spark.Dsl.Transformer.get_option/3` is not
matched: the transformers are the writer side (`ProcessDefaults` sets
the very options `Info` defaults), and a reader at runtime has a
compiled module, not a transformer's DSL state.

### D11. The warnings the strict lanes found

Loading every suite's test files once with `--warnings-as-errors`
(`--exclude test`, so no test runs) found:

- `test/shares.exs` in twelve packages, which the test loader warns
  about since Elixir 1.19 because it matches neither filter. Each
  package's `mix.exs` lists it in `test_ignore_filters`;
  `docs/agents/testing-fixtures.md` says so where it names the file.
- An Ash resource defined inside a test module
  (`LagrangeAdminWeb.Filters.OneOfTest.WidenedRun`): it derives
  `Inspect` after protocols are consolidated, which warns. It moves to
  `test/support/widened_run.ex`, compiled before consolidation.
- An unused alias in an admin-kit promoted test, an unused default in
  the kernel's passkey test, and `\|` inside an `~S|...|` sigil in
  `ops/test/gates/no_root_walk_test.exs` (deprecated; the sigil now uses
  braces).
- `ops/lib/lanes.ex` calling `LagrangeTestKit.Database`, which `ops`
  alone does not depend on. The gate runs from the root project, where
  the kit is loaded; `@compile {:no_warn_undefined, ...}` says so.

- Unused `require Ash.Query` in a hosting test and an unused alias in a
  model-access test; an unused default in a web-kit test helper.
- A model-access test that passes an out-of-type reason to
  `Backend.unavailable/3` on purpose: the type checker refuses the
  literal call, so the test calls through `apply/3` and still asserts
  the `FunctionClauseError`.
- Ash resources defined in test files in the observability and engine
  promoted tests. They move to each package's `test/support`; the
  engine's race fixtures take the `Lagrange.Engine.Test` namespace,
  because a module outside every boundary warns in a package that
  compiles the engine's support tree.

Dependency compile warnings print during the same run but are not
counted: Mix compiles dependencies before it loads the test files.

### D12. The ops suite was red on `main` for two causes, not one

`package_tests_test.exs` `:vocabulary` and `:overlap` failed because the
engine and kernel tests had grown builder words ("capture" in a fixture
flow's name) and duplicate or missing subject keys. The words are
renamed (`ReferenceCopy`, "read back"), each duplicate gets its own
scenario key, and each unkeyed test a `subject` tag; the ceilings in
`ops/baselines` are not raised.

`package_names_its_dependencies_test.exs:34` failed two ways. The
kernel's upgrader names `Lagrange.Engine` in its table of calls to
rewrite: a string table, not a call, and the kernel sits below the
engine, so `ops/layers.exs` declares it as a reach with its reason. And
the test timed out at 60 s: `Gatehouse.Graph.References.walk/2` over a
list of namespaces read and parsed a file once per namespace, 28 times
for each of 1,829 lib files. It now reads and parses once and walks the
AST per namespace; the test went from 104.6 s to 15.6 s and its sibling
from 71.1 s to 5.7 s (MEASURED 2026-11-05).

Merging `main` turned `:vocabulary` and `:overlap` red again: main's
new engine tests held one subject across three tests twice and four
scenarios across two tests each, and a comment and a test name used
"publish" and "page". Each such test gets its own `subject` beside the
scenario it keeps, and the words are reworded. The checks run only in
the ops suite, not in `precommit`, so a lane learns of a new hit only
when it runs that suite.

### D13. The `gatehouse_openspec` property failure was a timeout

The three properties were hunted directly: 9,000 runs of each
`obligation_lock_test.exs` property (`max_runs` 3,000 over three seeds)
and 6,000 of `archive_index_test.exs:93` (2,000 over three seeds), then
twelve whole-suite runs. None failed (MEASURED 2026-11-05). The only
failure mode left is the 60 s timeout: in the suite the archive
property was the slowest test at 5.7 s, and 87 % of a run was fixture
writes (three files per archived change). Under the load that timed out
14 kernel tests at 60 s, that is enough. The property now writes only
the delta spec the column it checks reads: 2.7 s to 0.9 s alone. A
fault that keeps one added id per row still fails it on its second run.

### D14. Causes of the kernel flakes

- `SlugTest`, `PasskeyTest` and `VerifyEmailDomainTest` name products
  through `Lagrange.Platform.Test.NamedProduct.named/1`, which defines a
  module under a `:global` lock. The lock id was `{module, name}`, and
  `:global` reads the second element as the requester: every caller
  with that name shared the lock, so two async tests defining "Acme" at
  once both entered, and the second failed with "currently being
  defined" (seed 776331). The requester is now the calling process. A
  test with 16 concurrent callers fails on the old id every run.
- `HttpTest`'s never-answering service accepted in a spawned process
  and the test asserted the accept had already arrived when the request
  returned; under load the acceptor had not yet run. The test now
  accepts nothing during the request and counts the queued connections
  after it, which is exact: the kernel queues each connection either
  way. Its 5 s wall-clock bound moved to the `:benchmark` tier (D4),
  and the kernel joined the benchmark lane of `mix test.live`.
- `TemplateTest` S2 builds two templates under the shared server's
  role lock, which every run's template build on the machine takes for
  its whole migration. Behind another suite's build the wait passed the
  60 s test timeout (seed 509640). The test names that lock and waits
  up to 10 minutes; nothing it asserts depends on the wait.
- `ListActiveTenantsTest` read a `.beam` that was not there (seed
  776331) while `mix precommit` compiled the same package's test build
  in the same checkout. That is two builds sharing one `_build`, not a
  test defect; the repeat runs ran with nothing else building there.

## Reuse record

- `mix test --repeat-until-failure` and `--warnings-as-errors`.
- `Ops.Lanes` and `Ops.PackageTests` in `ops/lib`.
- The gate's source rules (`Ops.Gates.SourceRules`, `ops/lib/gates/source_rules/`).
- `Lagrange.Engine.Pipeline.Info` and the engine's `DataCase`.
- `Ecto.Adapters.SQL.Sandbox.allow/3` for the boot task.

## Enforcement

- The test lanes fail on a warning in a test file (`testing/FR-1025`).
- The source rule fails the gate on a bypassing read
  (`engine/FR-573/S2`).
- Each flake fix carries the failing seed and the repeat run in its
  task's fault-injection record.

## Risks / Trade-offs

- **A benchmark runs only on request.** `mix test.live` is not part of
  `prepush`, so a regression past a benchmark's bound shows only when
  someone runs it. The unit tests keep the load-independent half.

- **`--warnings-as-errors` on tests can turn a lane red after a
  dependency upgrade** that deprecates a function the tests call. That
  is the same trade the compile step makes for `lib`.

- **`engine/FR-562`'s prose is wider than its code.** Its requirement
  says a flow with no `:model` step takes process defaults; the
  transformer applies them only to flows declared with steps. A role
  and stage flow with no model step keeps the agent defaults, which is
  what `engine/FR-573/S1` grades (D9). If `FR-562`'s code is widened to
  match its prose, S1's fixtures must declare a model step. Resolved by
  SCR-001 (owner, 2026-11-06): this change's engine delta narrows
  `FR-562` to flows declared with steps.

- **The openspec failure's seed was not found.** D13 names the cause
  the evidence leaves; if a logical failure exists below one in 15,000
  runs, the property's shrunk example in the next failing log names it.

- **The telemetry source rule crashes outside the test env.**
  `Gatehouse.SourceRules.Telemetry` calls `Lagrange.Observability.Catalog.events/0`,
  which reads `config :lagrange_kernel, :product`; only the test config
  sets it. `mix precommit` and `mix gatehouse.step` run in `:test` and
  pass, but `mix gatehouse.run precommit` typed by hand runs in `:dev`
  and the step exits with an `ArgumentError` instead of a finding. It
  predates this change (since d7ee6750) and is left to the gate's owner.

## Open Questions

None.

## Measurements

The records `docs/agents/measurements.md` summarizes under "Package
suites under load", moved here whole.

### Wall-clock bounds under load ("Tiers", `:benchmark`)

MEASURED 2026-11-05, load average about 50 on 14 cores: gatehouse's looping-link walk took 1.7 s against a 1 s bound, and the engine's quiet-tenant claim 552 ms against a 500 ms bound with an 18.7 ms idle baseline (seed 868876), both with nothing wrong. Both bounds moved to the `:benchmark` tier; the same claim measured 18.9 ms idle and 34.7 ms under the other tenant's load when run alone.

### Preloading a suite's modules (`LagrangeTestKit.start/1`)

MEASURED 2026-11-05: loading every module of the engine suite's loaded applications, 7894 modules, took 5 s at load average 55. Without it, tests that first called a module waited on the code server past the 60 s timeout (the kernel's 14 timeouts in one baseline run, the engine's `AtRunEndTest`).

### Walking every lib file under every namespace (`platform/FR-067`)

MEASURED 2026-11-05, load average about 60 on 14 cores: `package_names_its_dependencies_test.exs` walked 1,829 lib files under 28 top namespaces. With one parse per namespace its S1 test took 104.6 s and S2 71.1 s, both past the 60 s timeout in a full run; with one parse per file, 15.6 s and 5.7 s. A cached walk still read and hashed the file once per namespace: 1.5 s per 100 files.

### The archive index property (`verification/FR-075`)

MEASURED 2026-11-05: 30 runs wrote three fixture files per archived change, 1.7 s of writes against 0.25 s of rendering at load average about 60. The property took 5.7 s inside the `gatehouse_openspec` suite and 2.7 s alone; writing only the delta spec it checks, 0.9 s alone. 9,000 runs of each obligation-lock property, 6,000 of the archive property and twelve whole-suite runs found no failing seed.

### Repeating the engine and kernel suites (`testing/FR-1025`)

MEASURED 2026-11-05 on 14 cores, each run a separate `mix test --warnings-as-errors` from the package directory with the shared `deps`, so each drew its own seed. With the fixes in, the engine and kernel suites passed 20 runs each and failed none. Seven ran before merging `main`, at load average 25 to 47: engine seeds 466629, 385483, 647381, 244884, 420693, 813402, 843318; kernel 964256, 982381, 31344, 588544, 242049, 510080, 629225. Thirteen ran after it, at load average 8 to 25: engine 896787, 550629, 385319, 675852, 552958, 217252, 912399, 223636, 379390, 933563, 358703, 391207, 536517; kernel 385781, 143997, 224941, 612882, 38322, 467647, 754692, 844111, 761450, 613308, 991747, 40367, 934818. A run took 43 to 195 s.
