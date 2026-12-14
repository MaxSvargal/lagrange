defmodule LagrangePayments.Proration do
  @moduledoc "Deprecated: `PaymentProviders.Proration`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Proration. Removed after 2027-03-01."
  defdelegate amount(arg1, arg2, arg3), to: PaymentProviders.Proration

  @deprecated "Use PaymentProviders.Proration. Removed after 2027-03-01."
  defdelegate upgrade(arg1, arg2, arg3, arg4), to: PaymentProviders.Proration
end
