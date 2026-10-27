defmodule Lagrange.Engine.Tools do
  @moduledoc "The tools a pipeline exposes over MCP to its runs (`engine/FR-414/S6`)."
  @moduledoc tier: :internal

  alias Lagrange.Engine.Pipeline.Info

  @doc false
  @spec exposed(module()) :: [module()]
  def exposed(pipeline) do
    for %{mcp: true, implementation: module} <- Info.tools(pipeline), do: module
  end
end
