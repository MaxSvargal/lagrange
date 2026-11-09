defmodule LagrangeAdminWeb.Extension do
  @moduledoc """
  The admin kit as a product registers it (`web-shell/FR-431`): the shared
  feed the `/agents/live` sockets read. A product without an `extensions`
  section runs it by default.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: [LagrangeAdminWeb.AtlasLive.Feed]
end
