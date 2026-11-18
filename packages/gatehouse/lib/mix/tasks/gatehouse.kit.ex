defmodule Mix.Tasks.Gatehouse.Kit do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints the product's UI kit: its modules, components and purposes"
  @moduledoc """
  Prints each kit module `kit: [paths:]` in `.gatehouse.exs` names, its
  function components and the first paragraph of its `@moduledoc`, read
  from source by `Gatehouse.Kit` (`verification/FR-1340`).

      mix gatehouse.kit
  """
  use Mix.Task

  @impl Mix.Task
  def run([]) do
    case Gatehouse.Kit.parts(Gatehouse.Config.root()) do
      [] -> Mix.shell().info("kit: no module with a function component under `kit: [paths:]`")
      parts -> Mix.shell().info(Gatehouse.Kit.catalogue(parts))
    end
  end

  def run(_argv), do: Mix.raise("usage: mix gatehouse.kit")
end
