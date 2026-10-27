# guards: design/FR-433, a payment started on AmeriaBank's test server answers with a bank page
defmodule LagrangePayments.Live.AmeriaBankSandboxTest do
  @moduledoc """
  One payment of 10 AMD on the bank's public test merchant. Credentials come
  from the repo-root `.env`: AMERIABANK_CLIENT_ID, AMERIABANK_USERNAME and
  AMERIABANK_PASSWORD. Runs only under `mix test.live`.
  """

  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias LagrangePayments.Providers.AmeriaBank
  alias LagrangePayments.Test.MemoryOrderNumbers

  @moduletag :live
  @moduletag :ameriabank
  @moduletag timeout: 60_000

  @vars ~w(AMERIABANK_CLIENT_ID AMERIABANK_USERNAME AMERIABANK_PASSWORD)

  setup do
    values = Map.new(@vars, &{&1, System.get_env(&1)})

    missing = for {name, value} <- values, value in [nil, ""], do: name

    if missing != [] do
      flunk(
        "the AmeriaBank sandbox check needs #{Enum.join(Enum.sort(missing), ", ")} " <>
          "in the repo-root .env"
      )
    end

    start_supervised!(MemoryOrderNumbers)

    with_config(:lagrange_payments,
      ameriabank: [
        client_id: values["AMERIABANK_CLIENT_ID"],
        username: values["AMERIABANK_USERNAME"],
        password: values["AMERIABANK_PASSWORD"],
        mode: "test"
      ],
      order_numbers: MemoryOrderNumbers
    )
  end

  test "a 10 AMD payment starts, its page answers 302, and it reads pending" do
    order = %{
      id: "0d3c1f0e-5b7a-4e0b-9a52-3f1c2d4e5a6b",
      attempt: 1,
      currency: "AMD",
      total_cents: 1_000,
      email: "sandbox@example.com",
      lines: [%{name: "Sandbox check", unit_cents: 1_000, quantity: 1}]
    }

    assert {:ok, %{ref: ref, redirect: redirect}} =
             AmeriaBank.start(order, "https://shop.example.com/return", order.id, [])

    assert ref =~ ~r/^t\.[^.]+\.\d+$/,
           "no PaymentID in the ref #{inspect(ref)}"

    assert %Req.Response{status: 302} =
             Req.get!(redirect, redirect: false, retry: false, receive_timeout: 30_000)

    assert {:ok, %{status: :pending}} = AmeriaBank.payment(ref)
  end
end
