Code.require_file("support/fixture.exs", __DIR__)
Code.require_file("support/mutation_fixture.exs", __DIR__)
Code.require_file("support/git_fixture.exs", __DIR__)
Code.require_file("support/ports.exs", __DIR__)
Code.require_file("support/heavy_queue_fixture.exs", __DIR__)
Code.require_file("support/heavy_seats_fixture.exs", __DIR__)
Code.require_file("support/one_compile_fixture.exs", __DIR__)
Code.require_file("support/commit_gate_fixture.exs", __DIR__)
Mix.shell(Mix.Shell.Process)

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

# A test takes the heavy-run seats it sets up, never the host's: the attach
# cleared the host's heavy-run binding (`testing/FR-1231`, `testing/FR-1404`).
System.put_env("GATEHOUSE_HEAVY_SEATS", "/dev/null")

# `:benchmark` asserts a wall-clock bound; `mix test.live` runs it with `--only benchmark`.
ExUnit.start(
  exclude:
    [:benchmark] ++
      if(scratch?, do: [], else: [:scratch_project]) ++
      if(System.find_executable("lefthook"), do: [], else: [:lefthook]),
  timeout: 180_000
)
