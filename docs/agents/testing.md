# Writing tests here

The rules that decide whether a test is right live next to the machinery
that enforces them: `apps/axonn/test/support/data_case.ex` for the sandbox
tag, the two `test_helper.exs` for the tiers, `mix.exs`'s aliases for the
gates. Where those and these pages disagree, the executed code wins.

| Read | When |
| --- | --- |
| [`testing-runs.md`](testing-runs.md) | choosing what reruns, two runs colliding, a hung test, recording a speed |
| [`testing-tiers.md`](testing-tiers.md) | a test needs Docker, a browser, the agent CLI, the network or time; adding a tier |
| [`testing-evidence.md`](testing-evidence.md) | pinning a test to a requirement, the fault-injection record in `tasks.md`, browser tests, a gate that blocks you |
| [`testing-fixtures.md`](testing-fixtures.md) | `async:`, `Generators`, tenant isolation, cleanup, a failure that does not match the change |
| [`testing-pipelines.md`](testing-pipelines.md) | a pipeline, role or flow (the engine kit and its three tiers), an action's examples, recorded runs |

## Pick the run, not the suite

| While you are | Run | Costs |
| --- | --- | --- |
| iterating on one module | `mix test path/to/thing_test.exs` | 4.37s in `apps/axonn` on a reused server, MEASURED 2026-09-26 |
| iterating inside one app | `mix test --exclude machine_global:true` from that app | 109.0s / 2192 tests in `apps/axonn`, MEASURED 2026-09-03 |
| about to commit | `mix precommit` | 2.07s on a clean tree, MEASURED 2026-09-26 |
| checking what a diff can break | `mix test.affected --since main` | the test files whose closure holds a changed file; `--dry-run --explain` prints them and why |
| about to push to `main` | `mix prepush` | steps in `mix.exs` ([`gates.md`](gates.md) says why): `mix test.affected`, `mix test.contracts`, `mix test.tiers`. The whole tree took 1678s, MEASURED 2026-09-26 |
| after changing `ops/ports.exs` or `Ops.TestClosure` | `mix test.lanes --full` | every suite; records passes and fails on a closure miss |
| touching the sandbox or generation | `mix test --only machine_global:true` | ~250s, needs Docker |

Do not run all tests while you iterate: the suite is too long. Run only your
own, and let the git hooks run the rest at the end of the work. Before a
commit, `mix test.affected --since main` runs what your diff can reach. (unenforced)

## Tiers

A test that needs something this machine may lack is a tier: excluded by
default, turned on by one switch ([`testing-tiers.md`](testing-tiers.md)).

| Tag | Needs | Turned on by | Modules | Runs in |
| --- | --- | --- | --- | --- |
| `:machine_global` | the whole Postgres cluster to itself | on by default; excluded under `MIX_TEST_PARTITION` unless `AXONN_MACHINE_GLOBAL=1` | 40 | `prepush` own lanes, `ci.yml` own shard, `nightly.yml` unsharded |
| `:integration_docker` | a Docker daemon | probed — `docker info` answers 0 | 17 | both `ci.yml` suites, `nightly.yml` |
| `:integration_cli` | the real agent CLI | `AXONN_INTEGRATION_CLI=1` | 10 | `prepush` tier lanes (`mix test.tiers`), `nightly.yml` dispatch |
| `:integration_caddy` | a real Caddy admin socket | probed, after `docker compose --profile routing up -d` | 4 | `prepush` through `docker/run-routing-tests.sh` (`mix test.tiers`), `nightly.yml` routing job |
| `:integration_reference` | the public internet | `AXONN_INTEGRATION_REFERENCE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` |
| `:stripe_live` | Stripe test mode: a `sk_test_`/`rk_test_` `STRIPE_SECRET_KEY` in the repo-root `.env` | `AXONN_INTEGRATION_STRIPE=1` | 1 | `prepush` tier lane (`mix test.tiers`), `nightly.yml` `continue-on-error` when the secret is set |
| `:linux_bind_mount` | a bind mount that does not remap uids — Linux, not Docker Desktop's VM | probed — `:os.type()` is `{:unix, :linux}` | 1 | `prepush` tier lane on a Linux host only (`mix test.tiers` names it as not run elsewhere), `ci.yml` machine-global shard, `nightly.yml` unsharded |
| `:production_host` | the provisioned production host | probed — `/etc/axonn/production-host`, the file `ops/host/provision.sh` places | 14 | `ops/host/graders.sh`, on the host |
| `:playwright` | a browser driver AND the Chromium build that driver pins | probed (driver, then `browsers.json` against the registry) / `AXONN_REQUIRE_BROWSER` | 114 | `prepush` web lane (required), `ci.yml` web job |
| `:a11y` | a browser driver | `AXONN_A11Y=1` | 2 | `prepush` web lane, `ci.yml` web job |
| `:record_golden` | nothing outside the suite; it rewrites committed fixtures | `AXONN_RECORD_GOLDEN=1` | 1 | no job: run by hand to re-record the golden set, its output reviewed and committed |
| `:soak` | nothing — time | `AXONN_SOAK=1` | 1 | `prepush` web lane, `ci.yml` web job |

Modules counts the modules that carry the tag, including through one level
of `use` (`AxonnWeb.BrowserCase` tags every module that uses it).
`Axonn.OpenspecCheck.TierTable`, in `mix openspec.check`, checks the column.

**A tier that runs nowhere is a deleted test with a comment attached.**
Adding a tier adds its row here and the job that runs it, in the same
change; a row is never left with an empty "Runs in". (check: tier table)

## Surfaces and journeys

A declaration that reaches a person is tested from the declaration, not by
hand (`verification/FR-029` to `FR-037`).

- **The registry.** `AxonnWeb.Surface.Test` lists each generic renderer by
  kind (`:gate_ask`, `:run_progress`, `:role_word`, `:terminal_cause`,
  `:refusal`, `:action_form`, `:wall`) with its suite or the reason it has
  none. A suite is one line, `use AxonnWeb.Surface.Test, kind: kind`, in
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
  holds keeps its test. No surface key goes into `apps/axonn/overlap.baseline`.
- **Journeys.** `use AxonnWeb.Journey` in `test/axonn_web/journeys/` writes
  a person's path as `given`, `actor`, `visit`, `fill`, `press`, `answer`
  and `expect`, keyed `journey:<module>/<name>`; a failure names the step,
  counted from 1. `AxonnWeb.Journey.lint/1` refuses a `press` no reachable
  gate declares. `smoke: true` tags `:playwright`; the count may not rise
  above `apps/axonn_web/smoke.ceiling`.
- **Composed flows.** A companion `for:` a flow module takes `steps`
  examples: `start`, `tick`, `signal` and `answer`, each optionally aimed at
  a child step's run, then `outcome` and `expect roles:`. `steps` and `on`
  are exclusive.
- **Visual targets.** `AxonnWeb.Surface.Targets` lists every gate
  presentation in its default, refused and preview states; `lint/1` judges
  them by `mix design.lint`'s token rules, and `/dev/surfaces` (dev and test
  only) draws them all for the `:playwright` screenshot.
- **Ports.** `Axonn.Ports.Conformance` registers each port's fake suite,
  run on every push, and its real adapter's suite with a tier, or why it
  has none. `apps/axonn/test/axonn/verification/ports_conformance_test.exs`
  fails on a port the engine binds that has no entry.

The pilot's counts and what it kept:
[`measurements.md`](measurements.md#surfaces-before-derived-suites-surfaces-and-journeys).
