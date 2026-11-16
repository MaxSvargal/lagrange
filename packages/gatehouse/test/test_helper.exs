Code.require_file("support/fixture.exs", __DIR__)
Code.require_file("support/mutation_fixture.exs", __DIR__)
Code.require_file("support/git_fixture.exs", __DIR__)
Code.require_file("support/ports.exs", __DIR__)
Code.require_file("support/heavy_queue_fixture.exs", __DIR__)
Mix.shell(Mix.Shell.Process)

scratch? = System.get_env("LAGRANGE_PREPUSH") || System.get_env("GATEHOUSE_SCRATCH_PROJECT")

Gatehouse.Tests.Recorder.attach()

# `:benchmark` asserts a wall-clock bound; `mix test.live` runs it with `--only benchmark`.
ExUnit.start(
  exclude:
    [:benchmark] ++
      if(scratch?, do: [], else: [:scratch_project]) ++
      if(System.find_executable("lefthook"), do: [], else: [:lefthook])
)
