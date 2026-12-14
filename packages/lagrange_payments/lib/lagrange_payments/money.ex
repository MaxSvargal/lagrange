defmodule LagrangePayments.Money do
  @moduledoc "Deprecated: `PaymentProviders.Money`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Money. Removed after 2027-03-01."
  defdelegate exponent(arg1), to: PaymentProviders.Money

  @deprecated "Use PaymentProviders.Money. Removed after 2027-03-01."
  defdelegate from_decimal_string(arg1, arg2), to: PaymentProviders.Money

  @deprecated "Use PaymentProviders.Money. Removed after 2027-03-01."
  defdelegate normalize(arg1), to: PaymentProviders.Money

  @deprecated "Use PaymentProviders.Money. Removed after 2027-03-01."
  defdelegate to_decimal_string(arg1, arg2), to: PaymentProviders.Money
end
