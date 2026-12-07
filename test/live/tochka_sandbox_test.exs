# a payment started on Tochka's sandbox answers with a payment link
defmodule PaymentProviders.Live.TochkaSandboxTest do
  @moduledoc """
  One payment on Tochka's public sandbox, whose token and customer code are
  published in its documentation. The sandbox answers fixed examples, so a
  started link cannot be paid. Runs only under `mix test.live`.
  """

  use ExUnit.Case, async: false

  import PaymentProviders.TestConfig, only: [with_config: 2]

  alias PaymentProviders.Providers.Tochka

  @moduletag :live
  @moduletag :tochka
  @moduletag timeout: 60_000

  setup do
    with_config(:payment_providers,
      tochka: [
        jwt: "sandbox.jwt.token",
        customer_code: "1234567ab",
        merchant_id: "200000000001097"
      ]
    )

    :ok
  end

  test "the sandbox starts a payment and reads one back" do
    order = %{id: "live-1", attempt: 1, currency: "RUB", total_cents: 100, lines: []}

    assert {:ok, %{ref: ref, redirect: "https://" <> _link}} =
             Tochka.start(order, "https://example.com/back", "live-1")

    assert is_binary(ref)
    assert {:ok, %{currency: "RUB", status: status}} = Tochka.payment(ref)
    assert status in [:pending, :succeeded, :canceled, :waiting_for_capture]
  end
end
