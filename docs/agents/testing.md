# Writing tests here

A test's rules live next to the machinery that enforces them:
`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex` for the sandbox tag, the tier
registry for the tiers, `mix.exs`'s aliases for the gates. Where these pages disagree with them, the code wins.

| Read | When |
| --- | --- |
| [`testing-runs.md`](testing-runs.md) | choosing what reruns, two runs colliding, a hung test, recording a speed |
| [`testing-tiers.md`](testing-tiers.md) | a test needs Docker, a browser, the agent CLI, the network or time; adding a tier; a slow test ([Speed](testing-tiers.md#speed)) |
| [`testing-evidence.md`](testing-evidence.md) | pinning a test to a requirement, linking a scenario to its test, the fault-injection record in `tasks.md`, browser tests, signing your browser in, a gate that blocks you |
| [`testing-fixtures.md`](testing-fixtures.md) | `async:`, `Generators`, tenant isolation, cleanup, one spawn per subject, an unrelated failure |
| [`testing-pipelines.md`](testing-pipelines.md) | a pipeline, role or flow (the engine kit and its three tiers), an action's examples, recorded runs |
| [`testing-practices.md`](testing-practices.md) | writing or fixing a test: what replaces a sleep, a poll, global state or a browser |

## Pick the run, not the suite

| While you are | Run | Costs |
| --- | --- | --- |
| iterating on one module | `mix test path/to/thing_test.exs` | 4.37s in the Axonn product's `apps/axonn`, reused server, MEASURED 2026-09-26 |
| iterating inside one package | `MIX_DEPS_PATH="$PWD/../../deps" mix test --exclude machine_global:true` from `packages/<p>` (absolute: a relative path resolves from each dependency's directory) | 109.0s / 2192 tests in the Axonn product's `apps/axonn`, MEASURED 2026-09-03 |
| about to commit | nothing: the commit runs `precommit` on the staged tree; `mix precommit` is an optional dry run | 2.07s on a clean tree, MEASURED 2026-09-26 |
| checking what a diff can break | `mix test.affected --since main` | the tests whose closure holds a changed file; `--dry-run --explain` says why |
| rerunning a diff selection on the same tree | `mix gatehouse.affected --since-base --unpassed` | only the selected files with no recorded pass or whole-file skip; `--explain` names each dropped one |
| about to push to `main` (the train, the loop or the orchestrator; never a lane or an agent, `gates.md`) | `mix precommit` on the landed tree; the hook reads its green verdict (`testing/FR-1190`) | `mix check` never gates the push: it proves `main` after the move (`deployment/FR-295`). The whole tree took 1678s, MEASURED 2026-09-26 |
| after changing `ops/engine_ports.exs` or `Gatehouse.Tests.Closure` (the orchestrator; a lane names it in its hand-back) | `mix test.lanes --full` | every suite; records passes and fails on a closure miss |
| touching the sandbox or generation | `mix test --only machine_global:true` | ~250s, needs Docker |

Do not run all tests while you iterate: run your own; the git hooks run the
rest. (unenforced)

A `test.ceiling` overflow is reported. (check: product_tests)

A test never writes the OS environment: it declares a variable with
`with_env/1` or an `env:` tag, and a model credential through
`Lagrange.ModelAccess.Credentials`
([`testing-fixtures.md`](testing-fixtures.md#declared-test-state)).
(check: test_put_env)

A test lane ends what its tests leave running. Its VM runs with
`GATEHOUSE_LANE_RUN` set to a value of that run, and once the VM has
exited the lane ends every process that carries the value or was seen in
its tree at a sample with the same start time: its group TERM, KILL 2 s
on, then the process itself. Each one fails the lane, named under the
lanes that left the machine or checkout unclean as `LANE: left pid P
running: COMMAND (in CWD)`; the working directory points at the test's
tmp directory (`testing/FR-1522`, `testing/FR-1523`).
(check: packages/gatehouse/test/gatehouse/tests/watch_leftover_test.exs)

## Tiers

A test that needs something this machine may lack is a tier: excluded by
default, turned on by one switch, declared once in the registry
([`testing-tiers.md`](testing-tiers.md)).

The registry is `LagrangeTestKit.Tiers`: the kit's `tiers.exs` and this
repository's `ops/tiers.exs`.

| Tag | Needs | Turned on by | Runs in |
| --- | --- | --- | --- |
| `:machine_global` | the whole Postgres cluster to itself | on by default; excluded under `MIX_TEST_PARTITION` unless `LAGRANGE_MACHINE_GLOBAL=1` | `prepush` package suites |
| `:integration_docker` | a Docker daemon | `--only integration_docker`; `mix test.tiers` where `docker info` answers 0 | `mix test.tiers` and the loop host's nightly proof; a plain `mix test`, `mix test.affected` and `prepush` hold it back |
| `:integration_cli` | the real agent CLI | `LAGRANGE_INTEGRATION_CLI=1` | `mix test.live` on request; the `live` gate |
| `:playwright` | a browser driver AND the Chromium build that driver pins | probed (driver, then `browsers.json` against the registry) / `LAGRANGE_REQUIRE_BROWSER` | a product's web lane |
| `:a11y` | a browser driver | `LAGRANGE_A11Y=1` | a product's web lane |
| `:record_golden` | nothing outside the suite; it rewrites committed fixtures | `LAGRANGE_RECORD_GOLDEN=1` | a product's `mix fix --golden`, its diff reviewed and committed |
| `:quarantine` | nothing (it flips) | `--only quarantine` | `prepush` report-only step `test.quarantine` |
| `:soak` | nothing — time | `LAGRANGE_SOAK=1` | a product's web lane |
| `:benchmark` | a quiet machine: it asserts a wall-clock bound | `LAGRANGE_BENCHMARK=1` | `mix test.live` on request |
| `:local_play` | Ansible through `LagrangeHost.LocalPlay` in a scratch directory | `--only local_play`; `mix test.tiers` when `packages/lagrange_host/priv/**` or the lane package's `priv/**` changed, except on a converged host | `mix test.tiers`; a plain `mix test`, `mix test.affected` and `prepush` hold it back |
| `:topology_container` | a Docker daemon; the loop_host Molecule scenario with the loop's topology checks | `LAGRANGE_TOPOLOGY_CONTAINER=1` with `mix test.tiers` | the loop host's nightly proof; a plain `mix test`, `mix test.affected` and `prepush` hold it back |
| `:integration_vm` | a KVM check host over ssh, with qemu and cloud-image-utils, for fresh Ubuntu VMs | `LAGRANGE_CHECK_HOST=<user@host>` | `LAGRANGE_TEST_SILENCE_MS=3600000 mix test --only integration_vm` on request, a converge being silent for longer than the watchdog's default; a plain `mix test`, `mix test.affected` and `prepush` hold it back |
| `:integration_caddy` | a real Caddy admin socket | probed | a product's routing lane, where Caddy runs |
| `:systemd` | a systemd user manager `systemctl --user` reaches, as on the loop host | probed | the loop package's suite on a host with a user manager |
| `:ameriabank` | AmeriaBank's public test merchant and its `AMERIABANK_*` credentials in `.env` | `mix test.live` | `mix test.live` on request |
| `:tochka` | Tochka Bank's public sandbox, reached over the network | `mix test.live` | `mix test.live` on request |
| `:gateway_wire` | the network, the first time a ref in `ops/baselines/gateway_wire.tsv` is built | `LAGRANGE_GATEWAY_WIRE=1` | `prepush` tier lanes; a plain `mix test` and `mix test.affected` hold it back |

A flipping test takes `@tag quarantine: {"owner", ~D[2026-10-20]}`; `precommit`
refuses one over 14 days old or on a test the push changed, and with
`tests: [quarantine_ceiling: :fail]` also a count over the suite's row.

**A tier that runs nowhere is a deleted test with a comment attached.**
Its "Runs in" must name the job that runs it. (unenforced)

## Surfaces and journeys

A declaration that reaches a person is tested from the declaration, not by
hand (`verification/FR-029` to `FR-037`).

- **The registry.** `LagrangeWeb.Surface.Test` lists each generic renderer by
  kind (`:gate_ask`, `:run_progress`, `:role_word`, `:terminal_cause`,
  `:refusal`, `:action_form`, `:wall`) with its
  suite or the reason it has none. A suite is one line, `use LagrangeWeb.Surface.Test, kind: kind`, in
  a product's `test/<app>_web/surfaces/`; it registers one test per
  declaration and check, keyed `surface:<renderer>:<declaration>/<check>`,
  so a new declaration is tested on the next compile.
- **The four gate checks.** Every declared gate ask is drawn and checked:
  `renders` (its presentation), `fields` (every input, option and action,
  with defaults), `refusals` (each refused value is shown beside its field
  in every locale, the typed value kept) and `answers` (each action decides
  the gate and has its declared effect). The word kinds check `renders` and
  `translated`.
- **Deleting a hand-written test.** Only through the overlap registry: tag
  the test with the derived key it repeats, and the examples formatter
  reports the key held twice; then delete it. A behaviour no derived check
  holds keeps its test.
- **Journeys.** `use LagrangeWeb.Journey` in `test/<app>_web/journeys/`, keyed
  `journey:<module>/<name>`; its steps, act placement, client hooks
  (`journey_acts`) and waits (`journey_waits`):
  [`usage-rules.md`](../../packages/lagrange_test_kit_web/usage-rules.md).
- **Composed flows.** A companion `for:` a flow module takes `steps`
  examples (`start`, `tick`, `signal`, `answer`, then `outcome` and
  `expect roles:`); `steps` and `on` are exclusive.
- **Ports.** `Lagrange.Ports.Conformance` registers each port's fake suite and
  its real adapter's suite with a tier, or why it has none;
  `packages/lagrange_engine/test/promoted/derive_surface_tests_from_declarations/port_conformance_test.exs`
  fails on a
  bound port with no entry.

