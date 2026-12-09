defmodule LagrangePayments.Renewal do
  @moduledoc "Deprecated: `PaymentProviders.Renewal`, kept until 2027-03-01."
  @moduledoc tier: :public

  @type charge() :: PaymentProviders.Renewal.charge()

  @type outcome() :: PaymentProviders.Renewal.outcome()

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate confirm(arg1, arg2), to: PaymentProviders.Renewal

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate key(arg1, arg2, arg3), to: PaymentProviders.Renewal

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate lapses_at(arg1), to: PaymentProviders.Renewal

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate paid_in_full?(arg1, arg2), to: PaymentProviders.Renewal

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate retry_at(arg1, arg2, arg3), to: PaymentProviders.Renewal

  @deprecated "Use PaymentProviders.Renewal. Removed after 2027-03-01."
  defdelegate step(arg1, arg2, arg3), to: PaymentProviders.Renewal
end
