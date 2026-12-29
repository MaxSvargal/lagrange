Mix.shell(Mix.Shell.Process)

# A test takes the heavy-run seats it sets up, never the host's: a host
# bound in the environment a prepush runs in would make a test's run wait on
# the host seats that prepush and its neighbours hold (`testing/FR-1231`).
System.delete_env("GATEHOUSE_HOST_HEAVY_RUNS")
System.delete_env("GATEHOUSE_HOST_HEAVY_PORT")
System.put_env("GATEHOUSE_HEAVY_SEATS", "/dev/null")

# A test runs as the suite's lanes run it, with no actor and no prepush grant,
# so a test's prepush is not refused for the agent session that started it
# (`gates/FR-1580`). A test that reads either scopes its own value.
System.delete_env("GATEHOUSE_ACTOR")
System.delete_env("GATEHOUSE_PREPUSH_BY")

# A test's fixture repository names its own base, never the run's: a
# `GATEHOUSE_BASE=server/main` prepush would point every diff check in a
# fixture at a ref it lacks (`verification/FR-1003`). A test that reads the
# variable scopes its own value.
Gatehouse.Config.put_override(:base_env, :unset)

# A test reads the load it sets, never the machine's: a busy machine would
# put a gate's failed stub step over the ceiling and rerun it (`testing/FR-1349`).
Gatehouse.Config.put_override(:loadavg, 0.5)

scratch? = System.get_env("LAGRANGE_PREPUSH") || System.get_env("GATEHOUSE_SCRATCH_PROJECT")

Gatehouse.Tests.Recorder.attach()

Code.require_file("support/fixture.exs", __DIR__)
Code.require_file("support/mutation_fixture.exs", __DIR__)
Code.require_file("support/git_fixture.exs", __DIR__)
Code.require_file("support/code_links_fixture.exs", __DIR__)
Code.require_file("support/ports.exs", __DIR__)
Code.require_file("support/heavy_queue_fixture.exs", __DIR__)
Code.require_file("support/heavy_seats_fixture.exs", __DIR__)
Code.require_file("support/one_compile_fixture.exs", __DIR__)
Code.require_file("support/commit_gate_fixture.exs", __DIR__)

# A test takes the heavy-run seats it sets up, never the host's: the attach
# cleared the host's heavy-run binding (`testing/FR-1231`, `testing/FR-1404`).
System.put_env("GATEHOUSE_HEAVY_SEATS", "/dev/null")

# `:benchmark` asserts a wall-clock bound; `mix test.live` runs it with `--only benchmark`.
# A test reads the host readings and the waiting room it sets, never the machine's (`testing/FR-9330`).
System.put_env("GATEHOUSE_PROC", Path.join(System.tmp_dir!(), "gatehouse-test-no-proc"))

System.put_env(
  "GATEHOUSE_ROOM",
  Path.join(System.tmp_dir!(), "gatehouse-test-room-#{System.pid()}")
)

ExUnit.start(
  exclude:
    [:benchmark] ++
      if(scratch?, do: [], else: [:scratch_project]) ++
      if(System.find_executable("lefthook"), do: [], else: [:lefthook]),
  timeout: 180_000
)
