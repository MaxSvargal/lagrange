defmodule Axonn.Billing.DeclaredPaymentsTest do
  @moduledoc """
  `platform/FR-035/S1`: billing's provider is the product's declared
  `payments`, switched on by keys in runtime configuration; a configured
  `provider:` is used instead, and no keys means no billing.
  """
  # Sync: rewrites the global `config :axonn, Axonn.Billing`.
  use ExUnit.Case, async: false

  alias Axonn.Billing
  alias Axonn.Billing.Secret

  setup do
    previous = Application.get_env(:axonn, Billing)

    on_exit(fn ->
      if is_nil(previous),
        do: Application.delete_env(:axonn, Billing),
        else: Application.put_env(:axonn, Billing, previous)
    end)

    :ok
  end

  @tag subject: "Axonn.Billing/keys-alone-bill-through-declared"
  test "keys alone bill through the declared provider" do
    Application.put_env(:axonn, Billing, secret_key: Secret.new("sk_test_declared"))

    assert Billing.provider() == Axonn.Product.Declaration.identity().payments
    assert Billing.provider() == Axonn.Billing.Providers.Stripe
    assert Billing.enabled?()
  end

  @tag subject: "Axonn.Billing/configured-provider-used-instead-declared"
  test "a configured provider is used instead of the declared one" do
    Application.put_env(:axonn, Billing,
      provider: Axonn.Billing.Providers.Fake,
      secret_key: Secret.new("sk_test_declared")
    )

    assert Billing.provider() == Axonn.Billing.Providers.Fake
  end

  @tag subject: "Axonn.Billing/no-keys-no-provider-no"
  test "no keys and no provider is no billing" do
    Application.put_env(:axonn, Billing, [])

    assert Billing.provider() == nil
    refute Billing.enabled?()
  end
end
