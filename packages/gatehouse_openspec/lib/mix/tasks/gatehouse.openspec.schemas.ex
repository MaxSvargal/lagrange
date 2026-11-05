defmodule Mix.Tasks.Gatehouse.Openspec.Schemas do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Links openspec/schemas to the schemas gatehouse_openspec ships"
  @moduledoc """
  Links `openspec/schemas` under the `.gatehouse.exs` root to
  `Gatehouse.OpenSpec.Schemas.dir/0`, so the OpenSpec CLI finds the
  workflow schemas of the dependency this repository resolved. When
  `openspec/schemas` is a directory of the product's own schemas, each
  shipped schema it lacks is linked inside it instead.

      mix gatehouse.openspec.schemas
  """
  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    case Gatehouse.OpenSpec.Schemas.link(Gatehouse.Config.root()) do
      {:error, reason} -> Mix.raise(reason)
      :ok -> Mix.shell().info("openspec/schemas: linked #{Gatehouse.OpenSpec.Schemas.dir()}")
      :unchanged -> :ok
    end
  end
end
