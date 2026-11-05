defmodule Lagrange.Resource.PubSubCheckTest do
  @moduledoc """
  `platform/FR-120`: a subscription to a resource's PubSub topic outside a
  live view or live component is reported with its module and line, and
  fails the check outside the allowance; a live view folding the same topic
  is not a finding.
  """
  use ExUnit.Case, async: true

  # protects: platform/FR-120 -- no background module writes on a PubSub message it can lose

  alias Lagrange.Resource.PubSub.Check

  @resource """
  defmodule Shop.Document do
    use Ash.Resource, notifiers: [Ash.Notifier.PubSub]

    pub_sub do
      module(ShopWeb.Endpoint)
      prefix("documents")
      publish(:post, [:tenant_id])
    end
  end
  """

  @writer """
  defmodule Shop.Balances do
    use GenServer
    alias Phoenix.PubSub

    def init(tenant_id) do
      :ok = PubSub.subscribe(Shop.PubSub, "documents:" <> tenant_id)
      {:ok, tenant_id}
    end

    def handle_info(_message, tenant_id), do: {:noreply, recalculate(tenant_id)}

    defp recalculate(tenant_id), do: tenant_id
  end
  """

  @view """
  defmodule ShopWeb.DocumentsLive do
    use ShopWeb, :live_view

    def mount(_params, %{"tenant_id" => tenant_id}, socket) do
      if connected?(socket), do: Phoenix.PubSub.subscribe(Shop.PubSub, "documents:\#{tenant_id}")
      {:ok, socket}
    end
  end
  """

  @tag scenario: "platform/FR-120/S1"
  test "a background writer on PubSub is flagged" do
    assert [finding] =
             Check.scan([{"lib/shop/document.ex", @resource}, {"lib/shop/balances.ex", @writer}])

    assert %{file: "lib/shop/balances.ex", line: 6, module: "Shop.Balances", topic: "documents"} =
             finding

    assert {:error, [line]} = Check.check([finding], MapSet.new())
    assert line =~ "lib/shop/balances.ex:6"
    assert line =~ "Shop.Balances"

    assert :ok = Check.check([finding], MapSet.new([{"lib/shop/balances.ex", "Shop.Balances"}]))
  end

  @tag scenario: "platform/FR-120/S2"
  test "a live view's subscription is not a finding" do
    assert [] =
             Check.scan([{"lib/shop/document.ex", @resource}, {"lib/shop_web/live.ex", @view}])

    background =
      String.replace(@view, ["ShopWeb.DocumentsLive", "use ShopWeb, :live_view"], fn
        "ShopWeb.DocumentsLive" -> "ShopWeb.Background"
        _use -> "use GenServer"
      end)

    assert [%{module: "ShopWeb.Background"}] =
             Check.scan([{"lib/shop_web/background.ex", background}], prefixes: ["documents"])
  end

  @tag subject: "platform/FR-120/helper"
  test "a subscribe helper named in the options is a resource topic's" do
    source = """
    defmodule Shop.Mirror do
      def start, do: Shop.Feed.follow(:any)
    end
    """

    assert [] = Check.scan([{"lib/shop/mirror.ex", source}])

    assert [%{line: 2, topic: "Shop.Feed.follow"}] =
             Check.scan([{"lib/shop/mirror.ex", source}], helpers: [{Shop.Feed, :follow}])
  end

  @tag subject: "platform/FR-120/stale"
  test "a stale allowance line fails the check" do
    assert {:error, [line]} = Check.check([], MapSet.new([{"lib/gone.ex", "Gone"}]))
    assert line =~ "no longer found"
  end
end
