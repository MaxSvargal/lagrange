# Testing practices

One line per practice. `write-tests` applies this page in order; "Reach
for" names the `LagrangeTestKit.surface/0` entry first.

## Practices

| # | Rule | Reach for | Replaces | Source |
| --- | --- | --- | --- | --- |
| P1 {#lowest-layer} | Test at the lowest layer that holds the behaviour; a browser only for JavaScript | `ConnCase`; `Phoenix.LiveViewTest` | Playwright journeys for server-rendered acts | https://martinfowler.com/articles/practical-test-pyramid.html |
| P2 {#a-clock-you-move} | Read time through an injected clock; set it in the test | `Clock.freeze/1`, `Clock.advance/1`; `Lagrange.Engine.Clock.Fake` | `DateTime.utc_now` in lib, `DateTime.add(DateTime.utc_now…)` in tests | https://martinfowler.com/articles/nonDeterminism.html |
| P3 {#wait-on-events} | Wait on an event, not on time | `Events.listen/1`, `assert_event/2`, `refute_event/2` | `Eventually`, `holds?`, `value!`, `wait_until`, deadline loops | https://telemetry.hexdocs.pm/telemetry_test.html |
| P4 {#explicit-collaborators} | Pass config and collaborators explicitly; fake a port behind its behaviour | `Config.with_config/2`, `Ports.stub_port/2`, `Ports.expect_port/3` | `Application.put_env` in a test | https://dashbit.co/blog/mocks-and-explicit-contracts |
| P5 {#explicit-environment} | Inject credentials; read the OS environment in one place | `Env.with_env/1` | `System.put_env`, `System.delete_env` | https://dashbit.co/blog/mocks-and-explicit-contracts |
| P6 {#owner-per-test} | Let spawned processes inherit the test's sandbox owner | `DataCase`; `$callers`, `Sandbox.allow/3` | `shared: true` owners, `async: false` for the database | https://hexdocs.pm/ecto_sql/Ecto.Adapters.SQL.Sandbox.html |
| P7 {#drain-once} | Run one job with `perform_job/3`; drain once | `Engine.Test.settle/2`, `Platform.Test.settle/1` | `drain_queue` in loops | https://hexdocs.pm/oban/Oban.Testing.html |
| P8 {#seed-state-directly} | Seed state directly; walk an action only when it is under test | `Seed.seed!/3`; `given:`; `Generators` (`testing-fixtures.md`) | multi-action setup chains | https://hexdocs.pm/ash/testing.html |
| P9 {#hermetic} | Keep a test hermetic: no internet, no registry, no host git config or caller GIT_DIR, expensive fixtures built once | loopback hosts from `wait-on-events-and-loopback-hosts`; `build-generated-apps-offline-and-once`; `capture-once-and-replay-the-fixture`; `git init -b main`; `git init --bare -b main PATH` | real hosts, per-test `mix deps.get`, per-test captures, `git init` with no branch, `git init --bare` with no path | https://testing.googleblog.com/2017/04/where-do-our-flaky-tests-come-from.html |
| P10 {#lifecycle-in-the-test} | Tie lifecycle to the test | `start_supervised!/1`, `@tag tmp_dir: Gatehouse.Tests.TmpDir.run()`; `on_exit` only for the rest | `spawn` plus `on_exit` teardown, a bare `@tag :tmp_dir`, `System.tmp_dir` with `File.rm_rf` | https://hexdocs.pm/ex_unit/ExUnit.Callbacks.html |
| P11 {#process-internals} | Assert on output and messages, not process internals | public API, rendered HTML, telemetry; `trigger-liveview-redraws-and-seed-screens` | `:sys.get_state`, `replace_state`, `:erlang.trace`, `send(pid, :tick)` | https://hexdocs.pm/elixir/GenServer.html |
| P12 {#compiled-support} | Compile support code; load no script | `elixirc_paths(:test)` with `test/support`; `ship-the-test-kits-with-the-framework` | `Code.require_file` of support files | https://hexdocs.pm/mix/Mix.Tasks.Test.html |
| P13 {#quarantine-with-an-owner} | Quarantine a flaky test with an owner and a date, under a ceiling | `mix gatehouse.flake PATH --repeat 20 --load 2` to reproduce it under load; `@tag :quarantine` (`Tiers`); `mix test --repeat-until-failure N` | a silent `@tag :skip`, a retry loop | https://martinfowler.com/articles/nonDeterminism.html |
| P14 | Bound property runs per tier, in one place | `ExUnitProperties` with the central `max_runs` | per-test `max_runs` overrides | https://hexdocs.pm/stream_data/ExUnitProperties.html |
| P15 | Find slow modules by measuring | `mix test --slowest-modules`, `testing-runs.md` | guessing | https://hexdocs.pm/mix/Mix.Tasks.Test.html |
| P16 | Run a real model only on request | `mix test.live` for `:integration_cli` | a model call in a gate, tier or lane | `testing.md` |
| P17 {#declared-tiers} | Declare a suite's tiers in one place; turn one on by switch or probe | `start/1` with `tiers:` | ad-hoc `ExUnit.configure` excludes | `testing-tiers.md` |

## Anti-patterns

`LagrangeGen.TestHygiene` holds a row per rule, read by `source_rules`: a new
hit is refused, old hits count under `hygiene_<rule>` in each `test.ceiling`.
A generated app's `mix lagrange_gen.check_tests` only advises.

| Rule row | Pattern | Practice |
| --- | --- | --- |
| `sleep` | `Process.sleep`, `:timer.sleep` | P3 |
| `polls` | `Eventually`, `holds?`, `value!`, `wait_until`, deadline loops | P3 |
| `put_env` | `Application.put_env`, `delete_env` | P4 |
| `os_env` | `System.put_env`, `delete_env` | P5 |
| `process_internals` | `:sys.get_state`, `:sys.replace_state`, `:erlang.trace`, `:dbg` | P11 |
| `wall_clock` | `DateTime.utc_now`, `System.os_time` on the engine's run path | P2 |
| `internet_host` | a host outside loopback and reserved names | P9 |
| `support_require` | `Code.require_file` of support code | P12 |
| `oban_testing_use` | `use Oban.Testing` | P6 |
| `sandbox` | `Ecto.Adapters.SQL.Sandbox.mode`, `checkout`, `checkin`, `allow`, `unboxed_run` | P6 |
| `tmp_dir`, `link` (not kit-facing) | `System.tmp_dir(!)`, `File.ln_s(!)` | P10 |
| `sync_no_reason` | `use` of a case with `async: false` and no `reason:` | P6 |
| `unscoped_count` | a count over a bare resource or table: `Repo.aggregate(Run, :count)`, `Ash.count!(Run)`, `count(*)` with no `where` | P6 |

## Enforced today

A test line adds no pattern above; use the practice's entry. (check: source_rules)

A module that sets `async: false` must carry `# Sync: <name> -- <cause>` on
the line above, the name a `test/shares.exs` resource or intrinsic reason
(`testing/FR-081`). (check: package_tests)

A test that runs Ansible (`uvx`, `ansible`, `ansible-playbook`) calls
`LagrangeHost.LocalPlay.cmd/2`, not `System.cmd`. A play on `localhost` runs
every module as the developer on the real machine, so the call refuses
`become` (sudo is `false`) and a working directory that is not scratch.
(check: ops/test/gates/local_play_test.exs)

Code that signals a process group calls `Gatehouse.Signal.group/2`, never a
`kill` binary. procps-ng 4.0.4 `/usr/bin/kill -TERM -<pgid>` sends
`kill(-1, SIGTERM)` and ends every process of the user; the helper runs the
shell builtin and refuses a group below 2 and the caller's own group.
The same gate reads the shell scripts, Ansible YAML, Jinja templates and
systemd units: a `kill` there takes a literal positive pid, `$MAINPID`, a
variable an earlier `[ "$v" -gt 0 ]` proved positive, or a templated list kept
by `select('gt', 0)`; `pkill` and `killall` are refused. Signal 0 sends
nothing and passes.
(check: ops/test/gates/group_kill_test.exs)

Host for the loops: each loop is a systemd unit under `systemd-run --user` with
`loginctl enable-linger` for its user, because the end of an ssh or xrdp
session signals every process of that user and a prepush held by one dies with
it (`Connection closed`, then `SIGTERM received` in every lane).
