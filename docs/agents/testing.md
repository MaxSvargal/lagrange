# Writing tests here

A test's rules live next to the machinery that enforces them:
`apps/axonn/test/support/data_case.ex` for the sandbox tag, the tier
registry for the tiers, `mix.exs`'s aliases for the gates. Where these pages disagree with them, the code wins.

| Read | When |
| --- | --- |
| [`testing-runs.md`](testing-runs.md) | choosing what reruns, two runs colliding, a hung test, recording a speed |
| [`testing-tiers.md`](testing-tiers.md) | a test needs Docker, a browser, the agent CLI, the network or time; adding a tier |
| [`testing-evidence.md`](testing-evidence.md) | pinning a test to a requirement, linking a scenario to its test, the fault-injection record in `tasks.md`, browser tests, a gate that blocks you |
| [`testing-fixtures.md`](testing-fixtures.md) | `async:`, `Generators`, tenant isolation, cleanup, one spawn per subject, an unrelated failure |
| [`testing-pipelines.md`](testing-pipelines.md) | a pipeline, role or flow (the engine kit and its three tiers), an action's examples, recorded runs |
| [`testing-practices.md`](testing-practices.md) | writing or fixing a test: what replaces a sleep, a poll, global state or a browser |

## Pick the run, not the suite

| While you are | Run | Costs |
| --- | --- | --- |
| iterating on one module | `mix test path/to/thing_test.exs` | 4.37s in `apps/axonn`, reused server, MEASURED 2026-09-26 |
| iterating inside one app | `mix test --exclude machine_global:true` from that app | 109.0s / 2192 tests in `apps/axonn`, MEASURED 2026-09-03 |
| about to commit | `mix precommit` | 2.07s on a clean tree, MEASURED 2026-09-26 |
| checking what a diff can break | `mix test.affected --since main` | the tests whose closure holds a changed file; `--dry-run --explain` says why |
| about to push to `main` | `mix prepush` | static steps, then the suites, then the seed repeats ([`gates.md`](gates.md) says why). The whole tree took 1678s, MEASURED 2026-09-26 |
| after changing `ops/ports.exs` or `Gatehouse.Tests.Closure` | `mix test.lanes --full` | every suite; records passes and fails on a closure miss |
| touching the sandbox or generation | `mix test --only machine_global:true` | ~250s, needs Docker |

Do not run all tests while you iterate: run your own; the git hooks run the
rest. (unenforced)

A `test.ceiling` overflow is reported. (check: product_tests)

A test never writes the OS environment: it declares a variable with
`with_env/1` or an `env:` tag, and a model credential through
`Axonn.ModelAccess.Credentials`
([`testing-fixtures.md`](testing-fixtures.md#declared-test-state)).
(check: test_put_env)

## Tiers

A test that needs something this machine may lack is a tier: excluded by
default, turned on by one switch, declared once in the registry
([`testing-tiers.md`](testing-tiers.md)).

| Tag | Needs | Turned on by | Modules | Runs in |
| --- | --- | --- | --- | --- |
| `:machine_global` | the whole Postgres cluster to itself | on by default; excluded under `MIX_TEST_PARTITION` unless `AXONN_MACHINE_GLOBAL=1` | 40 | `prepush` own lanes, `ci.yml` own shard, `nightly.yml` unsharded |
| `:integration_docker` | a Docker daemon | probed — `docker info` answers 0 | 17 | both `ci.yml` suites, `nightly.yml` |
| `:integration_cli` | the real agent CLI | `AXONN_INTEGRATION_CLI=1` | 10 | `mix test.live` on request; `nightly.yml` dispatch |
| `:integration_caddy` | a real Caddy admin socket | probed, after `docker compose --profile routing up -d` | 4 | `prepush` through `docker/run-routing-tests.sh` (`mix test.tiers`), `nightly.yml` routing job |
| `:integration_reference` | the public internet | `AXONN_INTEGRATION_REFERENCE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` |
| `:stripe_live` | Stripe test mode: a `sk_test_`/`rk_test_` `STRIPE_SECRET_KEY` in the repo-root `.env` | `AXONN_INTEGRATION_STRIPE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` when the secret is set |
| `:linux_bind_mount` | a bind mount that does not remap uids — Linux, not Docker Desktop's VM | probed — `:os.type()` is `{:unix, :linux}` | 1 | `prepush` tier lane on Linux only, `ci.yml` machine-global shard, `nightly.yml` unsharded |
| `:production_host` | the provisioned production host | probed — `/etc/axonn/production-host`, the file `ops/host/provision.sh` places | 14 | `ops/host/graders.sh`, on the host |
| `:playwright` | a browser driver AND the Chromium build that driver pins | probed (driver, then `browsers.json` against the registry) / `AXONN_REQUIRE_BROWSER` | 16 | `prepush` web lane (required), `ci.yml` web job |
| `:a11y` | a browser driver | `AXONN_A11Y=1` | 2 | `prepush` web lane, `ci.yml` web job |
| `:record_golden` | nothing outside the suite; it rewrites committed fixtures | `AXONN_RECORD_GOLDEN=1` | 1 | `mix fix --golden` (`Ops.GoldenRepair`), its diff reviewed and committed |
| `:soak` | nothing — time | `AXONN_SOAK=1` | 1 | `prepush` web lane, `ci.yml` web job |
| `:network` | hosts outside the run; no network guard | `AXONN_TEST_NETWORK=1` | 2 | by hand |
| `:model` | a model provider; no network guard | `AXONN_TEST_MODEL=1` | 0 | by hand |
| `:quarantine` | nothing (it flips) | `--only quarantine` | 0 | `prepush` report-only step `test.quarantine` |

Modules counts the modules, `describe`s and tests carrying the tag, through
one level of `use` and smoke journeys; `mix openspec.check` checks it.

A flipping test takes `@tag quarantine: {"owner", ~D[2026-10-20]}`; `precommit`
refuses one over 14 days old or on a test the push changed.

**A tier that runs nowhere is a deleted test with a comment attached.**
Its "Runs in" must name the job that runs it. (check: tier table)

## Surfaces and journeys

A declaration that reaches a person is tested from the declaration, not by
hand (`verification/FR-029` to `FR-037`).

- **The registry.** `AxonnWeb.Surface.Test` lists each generic renderer by
  kind (`:gate_ask`, `:run_progress`, `:role_word`, `:terminal_cause`,
  `:refusal`, `:action_form`, `:wall`) with its
  suite or the reason it has none. A suite is one line, `use AxonnWeb.Surface.Test, kind: kind`, in
  `apps/axonn_web/test/axonn_web/surfaces/`; it registers one test per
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
- **Journeys.** `use AxonnWeb.Journey` in `test/axonn_web/journeys/` writes
  a person's path as `given`, `actor`, `visit`, `fill`, `press`, `answer`
  and `expect`, keyed `journey:<module>/<name>`; a failure names the step.
  `lint/1` refuses a `press` no reachable gate declares. `smoke: true` tags
  `:playwright`, under `apps/axonn_web/smoke.ceiling`.
- **Act placement.** An `act` runs in a browser; end it with `needs: :live`
  and it runs against the LiveView, no browser session opened. Every other
  step is `:live`. Name the client hooks an act drives with `hooks: [...]`;
  a smoke journey holds a `needs: :browser` step, and a registered hook no
  browser act names is listed in `apps/axonn_web/test/journey_hooks.uncovered`,
  which only shrinks (`mix precommit`, step `journey_acts`).
- **Waits.** A journey waits in the page: `AxonnWeb.BrowserCase.await_page/4`
  for the top page, `AxonnWeb.TestSupport.FrameProbe.await!/4` inside a
  design frame, or an event. `Eventually` and monotonic-deadline loops in a
  journey file or the support it requires are refused (`journey_waits`
  source rule); the files it still allows only shrink.
- **Composed flows.** A companion `for:` a flow module takes `steps`
  examples (`start`, `tick`, `signal`, `answer`, then `outcome` and
  `expect roles:`); `steps` and `on` are exclusive.
- **Visual targets.** `AxonnWeb.Surface.Targets` lists every gate
  presentation in its default, refused and preview states; `lint/1` judges
  them by `mix design.lint`'s token rules; `/dev/surfaces` draws them.
- **Ports.** `Axonn.Ports.Conformance` registers each port's fake suite and
  its real adapter's suite with a tier, or why it has none;
  `apps/axonn/test/axonn/verification/ports_conformance_test.exs` fails on a
  bound port with no entry.

The pilot's counts and what it kept:
[`measurements.md`](measurements.md#surfaces-before-derived-suites-surfaces-and-journeys).
