defmodule Axonn.Engine.Mcp.Scope do
  @moduledoc """
  A grant scope of `Axonn.Engine.Mcp` other than a run's (`agents/FR-414/S7`):
  the tool modules a grant of that scope may list and call, in order.
  """
  @moduledoc tier: :extension

  @callback tools(grant :: map()) :: [module()]
end
