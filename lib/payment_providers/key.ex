defmodule PaymentProviders.Key do
  @moduledoc """
  The one rule for whether a Stripe secret key moves real money
  (`billing/FR-012`). `sk_live_` and `rk_live_` are live, `sk_test_` and
  `rk_test_` are test, and anything else is not a secret key: never used to
  call Stripe, and never shown as live or as test.
  """
  @moduledoc tier: :public

  @type mode :: :live | :test | :not_a_secret_key
  @type looks_like :: :publishable_key | :webhook_secret | :unknown

  @doc "What `value` is as a Stripe secret key."
  @spec mode(term()) :: mode()
  def mode("sk_live_" <> _rest), do: :live
  def mode("rk_live_" <> _rest), do: :live
  def mode("sk_test_" <> _rest), do: :test
  def mode("rk_test_" <> _rest), do: :test
  def mode(_value), do: :not_a_secret_key

  @doc "What a value that is not a secret key looks like, so a person can be told."
  @spec looks_like(term()) :: looks_like()
  def looks_like("pk_" <> _rest), do: :publishable_key
  def looks_like("whsec_" <> _rest), do: :webhook_secret
  def looks_like(_value), do: :unknown
end
