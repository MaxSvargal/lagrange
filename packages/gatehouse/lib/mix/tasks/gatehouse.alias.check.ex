defmodule Mix.Tasks.Gatehouse.Alias.Check do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Fails when a gate the pre-push hook reads is a mix alias that records no pass"
  @moduledoc """
  Resolves each gate the trunk pre-push hook reads (`precommit`, `prepush`) in the
  project's `mix.exs` and exits 1 when it is a mix alias whose last element is
  not `gatehouse.passed.record GATE`, naming the product, the alias, the gate
  and the line to add (`testing/FR-1286`). A gate Gatehouse runs itself and a
  gate with no alias pass. The product preset's `precommit` runs it as the
  `alias_check` step.

      mix gatehouse.alias.check
  """
  use Mix.Task

  @impl Mix.Task
  def run([]) do
    case Gatehouse.AliasCheck.run(Mix.Project.config()) do
      :ok ->
        Mix.shell().info("alias_check: each gate alias the pre-push hook reads records its pass")

      {:error, text} ->
        Mix.shell().error(text)
        exit({:shutdown, 1})
    end
  end

  def run(_argv), do: Mix.raise("Usage: mix gatehouse.alias.check")
end
