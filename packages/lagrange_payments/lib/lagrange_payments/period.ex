defmodule LagrangePayments.Period do
  @moduledoc "Deprecated: `PaymentProviders.Period`, kept until 2027-03-01."
  @moduledoc tier: :public

  @type interval() :: PaymentProviders.Period.interval()

  @deprecated "Use PaymentProviders.Period. Removed after 2027-03-01."
  defdelegate following(arg1, arg2, arg3), to: PaymentProviders.Period

  @deprecated "Use PaymentProviders.Period. Removed after 2027-03-01."
  defdelegate shift(arg1, arg2, arg3), to: PaymentProviders.Period
end
