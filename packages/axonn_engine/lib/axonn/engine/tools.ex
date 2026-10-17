defmodule Axonn.Engine.Tools do
  @moduledoc "The tools a pipeline exposes over MCP to its runs (`agents/FR-414/S6`)."

  alias Axonn.Engine.Pipeline.Info

  @doc "The modules of `pipeline`'s tools declared `mcp true`, in declared order."
  @spec exposed(module()) :: [module()]
  def exposed(pipeline) do
    for %{mcp: true, implementation: module} <- Info.tools(pipeline), do: module
  end
end
