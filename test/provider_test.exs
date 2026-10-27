# guards: design/FR-334, one idempotency key per payment attempt and per refund
defmodule LagrangePayments.ProviderTest do
  use ExUnit.Case, async: true

  alias LagrangePayments.Provider

  @uuid "0b8f6c1e-3a52-4d7e-9c41-5f2a8d9e7b13"

  test "an order's payment key names the order and its attempt" do
    assert Provider.key(%{id: "o-1"}) == "order-o-1-1"
    assert Provider.key(%{id: "o-1", attempt: nil}) == "order-o-1-1"
    assert Provider.key(%{id: "o-1", attempt: 3}) == "order-o-1-3"
  end

  test "a key for an order id fits YooKassa's 64 characters" do
    assert String.length(Provider.key(%{id: @uuid, attempt: 999})) <= 64
    assert String.length(Provider.refund_key(%{id: @uuid}, 999)) <= 64
  end

  test "a refund's key names the order and how many refunds it had" do
    assert Provider.refund_key(%{id: "o-1"}, 0) == "refund-o-1-0"
    assert Provider.refund_key(%{id: "o-1"}, 2) == "refund-o-1-2"
  end
end
