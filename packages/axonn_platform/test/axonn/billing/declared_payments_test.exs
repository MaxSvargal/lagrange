defmodule Axonn.Billing.DeclaredPaymentsTest do
  @moduledoc """
  `platform/FR-035/S1`: billing's provider is the product's declared
  `payments`, switched on by keys in runtime configuration; a configured
  `provider:` is used instead, and no keys means no billing.
  """
  use ExUnit.Case, async: true

  alias Axonn.Billing
  alias Axonn.Billing.Secret

  setup do
    :ok
  end

  @tag subject: "Axonn.Billing/keys-alone-bill-through-declared"
  test "keys alone bill through the declared provider" do
    Axonn.TestKit.Config.with_config(:axonn, %{
      Billing => [secret_key: Secret.new("sk_test_declared")]
    })

    assert Billing.provider() == Axonn.Product.Declaration.identity().payments
    assert Billing.provider() == Axonn.Billing.Providers.Stripe
    assert Billing.enabled?()
  end

  @tag subject: "Axonn.Billing/configured-provider-used-instead-declared"
  test "a configured provider is used instead of the declared one" do
    Axonn.TestKit.Config.with_config(:axonn, %{
      Billing => [
        provider: Axonn.Billing.Providers.Fake,
        secret_key: Secret.new("sk_test_declared")
      ]
    })

    assert Billing.provider() == Axonn.Billing.Providers.Fake
  end

  @tag subject: "Axonn.Billing/no-keys-no-provider-no"
  test "no keys and no provider is no billing" do
    Axonn.TestKit.Config.with_config(:axonn, %{Billing => []})
    assert Billing.provider() == nil
    refute Billing.enabled?()
  end
end
