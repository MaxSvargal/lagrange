defmodule Lagrange.Product.ChannelsTest do
  @moduledoc "`Lagrange.Product.channels/2` hides a channel whose adapter is unavailable unless asked for all."
  use ExUnit.Case, async: true

  defmodule Pager do
    @moduledoc false
    @behaviour Lagrange.Accounts.Notification.Channel

    def available?, do: false

    @impl true
    def deliver(_recipient, _description, _opts), do: :ok
  end

  defmodule PagerProduct do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Pager")
      currency(:usd)
    end

    notifications do
      channel(:pager, adapter: Lagrange.Product.ChannelsTest.Pager)
    end
  end

  @tag subject: "Lagrange.Product.channels/2/all-holds-an-unavailable-channel"
  test "the default list hides an unavailable channel and `all: true` holds it" do
    refute :pager in Enum.map(Lagrange.Product.channels(PagerProduct), & &1.name)
    assert :pager in Enum.map(Lagrange.Product.channels(PagerProduct, all: true), & &1.name)
  end
end
