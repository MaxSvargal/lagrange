defmodule Lagrange.ModelAccess.ToolNames do
  @moduledoc """
  A platform tool's name as the running product offers it (`model-access/FR-059`).
  Stored profiles and events may name it under the old server, and every launch
  reads such a name through here.
  """
  @moduledoc tier: :internal

  @old_prefix "mcp__axonn__"

  @doc "The prefix of the names the running product offers."
  @spec prefix() :: String.t()
  def prefix, do: "mcp__" <> Lagrange.Config.product_slug() <> "__"

  @doc "`name`, moved from the old server to the product's own."
  @spec current(String.t() | atom()) :: String.t()
  def current(name) do
    case to_string(name) do
      @old_prefix <> tool -> prefix() <> tool
      other -> other
    end
  end
end
