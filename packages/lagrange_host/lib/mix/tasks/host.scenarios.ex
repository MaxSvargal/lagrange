defmodule Mix.Tasks.Host.Scenarios do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Names the Molecule scenarios a diff reaches"
  @moduledoc """
  Names the Molecule scenarios a git range changes the roles of.

      mix host.scenarios affected RANGE

  `RANGE` goes to `git diff --name-only`, so a lane rebased onto `main` passes
  `OLD..NEW`. Each scenario whose converged roles hold a changed file is printed on a
  line of its own. A changed file under the Ansible tree outside every role names every
  scenario, and a changed file in a scenario's own folder names that scenario alone
  (`testing/FR-1005`).
  """
  use Mix.Task

  @impl Mix.Task
  def run(["affected", range]) do
    root = File.cwd!()
    config = if File.regular?(Path.join(root, "ops/host.exs")), do: LagrangeHost.load(root)
    shell = Mix.shell()
    for name <- LagrangeHost.Molecule.affected(config, root, range), do: shell.info(name)
    :ok
  end

  def run(_argv), do: Mix.raise("usage: mix host.scenarios affected RANGE")
end
