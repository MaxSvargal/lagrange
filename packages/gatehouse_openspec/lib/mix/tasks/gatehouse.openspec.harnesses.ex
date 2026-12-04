defmodule Mix.Tasks.Gatehouse.Openspec.Harnesses do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Installs the orchestrator into each harness on PATH"
  @moduledoc """
  The harness step of `mix setup` (`coding-loop/FR-759`), as
  `Gatehouse.OpenSpec.SetupHarnesses` runs it: one line per harness, and a
  non-zero exit when one failed.

      mix gatehouse.openspec.harnesses
      LAGRANGE_SETUP_HARNESSES=codex mix gatehouse.openspec.harnesses
  """
  use Mix.Task

  @impl Mix.Task
  def run(_argv) do
    results = Gatehouse.OpenSpec.SetupHarnesses.run()

    for {harness, result, detail} <- results,
        do: Mix.shell().info("#{harness}: #{result} (#{detail})")

    if Enum.any?(results, &(elem(&1, 1) == :failed)), do: exit({:shutdown, 1})
  end
end
