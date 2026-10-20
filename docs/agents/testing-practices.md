# Testing practices

One line per practice: the rule, the helper to reach for (or the open change
that adds it), the form it replaces, and its source. Sources: the
test-rewrite research, 2026-10-20. The `write-tests` skill applies this
page in order. `Axonn.TestKit.surface/0` is generated from the same rows
once `publish-the-test-kit-as-one-surface` lands.

## Practices

| # | Rule | Reach for | Replaces | Source |
| --- | --- | --- | --- | --- |
| P1 {#lowest-layer} | Test at the lowest layer that holds the behaviour; a browser only for JavaScript | `Phoenix.LiveViewTest`, PhoenixTest conn mode; `demote-journey-acts-to-liveview` | Playwright journeys for server-rendered acts | https://martinfowler.com/articles/practical-test-pyramid.html |
| P2 {#a-clock-you-move} | Read time through an injected clock; set it in the test | `Axonn.Engine.Clock.Fake` (`bind`, `advance`); `settle-engine-runs-on-a-fake-clock`; `Clock.freeze/1` in the kit | `DateTime.utc_now` in lib, `DateTime.add(DateTime.utc_now…)` in tests | https://martinfowler.com/articles/nonDeterminism.html |
| P3 {#wait-on-events} | Wait on an event, not on time | `:telemetry_test.attach_event_handlers/2`, `assert_receive`; `assert_event/2` from `wait-on-events-and-loopback-hosts` | `Eventually`, `holds?`, `value!`, `wait_until`, monotonic-deadline loops | https://telemetry.hexdocs.pm/telemetry_test.html |
| P4 {#explicit-collaborators} | Pass config and collaborators explicitly; fake a port behind its behaviour | `with_config` (`Axonn.TestKit.Config`), the port's fake from `Axonn.Ports.Conformance`; `stub_port/2` in the kit | `Application.put_env` in a test | https://dashbit.co/blog/mocks-and-explicit-contracts |
| P5 {#explicit-environment} | Inject credentials; read the OS environment in one place | `inject-credentials-not-os-env`; `with_env/1` in the kit | `System.put_env`, `System.delete_env` | https://dashbit.co/blog/mocks-and-explicit-contracts |
| P6 {#owner-per-test} | Let spawned processes inherit the test's sandbox owner | `$callers`, `Ecto.Adapters.SQL.Sandbox.allow/3`; `carry-the-test-owner-through-every-process` | `shared: true` owners, `async: false` for the database | https://hexdocs.pm/ecto_sql/Ecto.Adapters.SQL.Sandbox.html |
| P7 | Run one job with `perform_job/3`; drain once | `Oban.Testing` (`perform_job/3`, `assert_enqueued`) | `drain_queue` in loops, `Eventually` around a drain | https://hexdocs.pm/oban/Oban.Testing.html |
| P8 {#seed-state-directly} | Seed state directly; walk an action only when the action is under test | `Generators` (`testing-fixtures.md`), `Ash.Seed`; `seed!/2` in the kit | multi-action setup chains | https://hexdocs.pm/ash/testing.html |
| P9 | Keep a test hermetic: no internet, no registry, expensive fixtures built once | loopback hosts from `wait-on-events-and-loopback-hosts`; `build-generated-apps-offline-and-once`; `capture-once-and-replay-the-fixture` | real hosts, per-test `mix deps.get`, per-test captures | https://testing.googleblog.com/2017/04/where-do-our-flaky-tests-come-from.html |
| P10 | Tie lifecycle to the test | `start_supervised!/1`, `@tag :tmp_dir`; `on_exit` only for the rest | `spawn` plus `on_exit` teardown, `System.tmp_dir` with `File.rm_rf` | https://hexdocs.pm/ex_unit/ExUnit.Callbacks.html |
| P11 | Assert on output and messages, not on process internals | public API, rendered HTML, telemetry; `trigger-liveview-redraws-and-seed-screens` | `:sys.get_state`, `:sys.replace_state`, `:erlang.trace`, `send(pid, :tick)` | https://hexdocs.pm/elixir/GenServer.html |
| P12 | Compile support code; load no script | `elixirc_paths(:test)` with `test/support`; `ship-the-test-kits-with-the-framework` | `Code.require_file` of support files | https://hexdocs.pm/mix/Mix.Tasks.Test.html |
| P13 {#quarantine-with-an-owner} | Quarantine a flaky test with an owner and a date, under a ceiling | `quarantine-seed-flips-and-key-the-studio-world`; `mix test --repeat-until-failure N` | a silent `@tag :skip`, a retry loop | https://martinfowler.com/articles/nonDeterminism.html |
| P14 | Bound property runs per tier, in one place | `ExUnitProperties` with the central `max_runs` | per-test `max_runs` overrides | https://hexdocs.pm/stream_data/ExUnitProperties.html |
| P15 | Find slow modules from measurements | `mix test --slowest-modules`, `testing-runs.md` | guessing | https://hexdocs.pm/mix/Mix.Tasks.Test.html |
| P16 | Run a real model only on request | `mix test.live` for `:integration_cli` | a model call in any gate, tier or lane | `testing.md` |
| P17 {#declared-tiers} | Declare a suite's tiers in one place; turn one on by switch or probe | `Axonn.TestKit.start/1` with `tiers:` | ad-hoc `ExUnit.configure` excludes | `testing-tiers.md` |

## Anti-patterns

`hold-every-test-tree-to-one-hygiene-rule-set` adds one rule per row to the
`source_rules` step: new hits are refused, and old hits are counted under
`hygiene_<rule>` rows in each `test.ceiling`. In a generated app the same
rows are advice to the Coder, not a failed build.

| Rule row | Pattern | Practice |
| --- | --- | --- |
| `sleep` | `Process.sleep`, `:timer.sleep` | P3 |
| `polls` | `Eventually`, `holds?`, `value!`, `wait_until`, deadline loops | P3 |
| `put_env` | `Application.put_env`, `delete_env` | P4 |
| `os_env` | `System.put_env`, `delete_env` | P5 |
| `process_internals` | `:sys.get_state`, `:sys.replace_state`, `:erlang.trace`, `:dbg` | P11 |
| `wall_clock` | `DateTime.utc_now`, `System.monotonic_time` deadlines | P2 |
| `internet_host` | a host outside loopback and the reserved names | P9 |
| `support_require` | `Code.require_file` of a support file | P12 |

## Enforced today

Never sleep in a test: wait on the event the code emits (P3). (check: product_tests, package_tests)

A module that sets `async: false` must carry a `# Sync:` reason on the line
above, naming the shared state it guards. (check: product_tests, package_tests)
