if Code.ensure_loaded?(Gatehouse.Tests.Lanes.Table) do
  defmodule LagrangeGen.Lanes do
    @moduledoc """
    A generated app's lane table for `mix gatehouse.affected`
    (`verification/FR-066`): one lane, the app's own suite.
    """
    @moduledoc tier: :public
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: [{"app", "", [], [{"MIX_ENV", "test"}]}]

    @impl true
    def split(_name), do: :single
  end
end
