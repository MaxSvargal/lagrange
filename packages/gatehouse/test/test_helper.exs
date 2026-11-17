Code.require_file("support/fixture.exs", __DIR__)
Code.require_file("support/mutation_fixture.exs", __DIR__)
Code.require_file("support/git_fixture.exs", __DIR__)
Code.require_file("support/ports.exs", __DIR__)
Code.require_file("support/heavy_queue_fixture.exs", __DIR__)
Code.require_file("support/one_compile_fixture.exs", __DIR__)
Mix.shell(Mix.Shell.Process)

# A test takes the heavy-run seats it sets up, never the host's: a host
# bound in the environment a prepush runs in would make a test's run wait on
# the host seats that prepush and its neighbours hold (`testing/FR-1231`).
System.delete_env("GATEHOUSE_HOST_HEAVY_RUNS")
System.delete_env("GATEHOUSE_HOST_HEAVY_PORT")

scratch? = System.get_env("LAGRANGE_PREPUSH") || System.get_env("GATEHOUSE_SCRATCH_PROJECT")

Gatehouse.Tests.Recorder.attach()

# `:benchmark` asserts a wall-clock bound; `mix test.live` runs it with `--only benchmark`.
ExUnit.start(
  exclude:
    [:benchmark] ++
      if(scratch?, do: [], else: [:scratch_project]) ++
      if(System.find_executable("lefthook"), do: [], else: [:lefthook])
)
