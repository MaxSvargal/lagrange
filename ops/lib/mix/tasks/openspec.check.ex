defmodule Mix.Tasks.Openspec.Check do
  @shortdoc "Runs every OpenSpec and docs process check over one read of openspec/"
  @moduledoc """
  Runs `Ops.Gates.steps(:openspec_check)`, every check even after one fails,
  and exits non-zero when any failed.

      mix openspec.check
  """

  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    results = Gatehouse.Gates.run(Ops.Gates.steps(:openspec_check))
    Gatehouse.Catches.record(Gatehouse.Config.root(), "openspec.check", results)
    Gatehouse.Gates.report("openspec.check", results)
  end
end
