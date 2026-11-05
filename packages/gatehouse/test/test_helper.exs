Code.require_file("support/fixture.exs", __DIR__)
Code.require_file("support/mutation_fixture.exs", __DIR__)
Code.require_file("support/git_fixture.exs", __DIR__)
Mix.shell(Mix.Shell.Process)

scratch? = System.get_env("LAGRANGE_PREPUSH") || System.get_env("GATEHOUSE_SCRATCH_PROJECT")

ExUnit.start(
  exclude:
    if(scratch?, do: [], else: [:scratch_project]) ++
      if(System.find_executable("lefthook"), do: [], else: [:lefthook])
)
