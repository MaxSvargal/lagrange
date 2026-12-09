defmodule LagrangePayments.Key do
  @moduledoc "Deprecated: `PaymentProviders.Key`, kept until 2027-03-01."
  @moduledoc tier: :public

  @type looks_like() :: PaymentProviders.Key.looks_like()

  @type mode() :: PaymentProviders.Key.mode()

  @deprecated "Use PaymentProviders.Key. Removed after 2027-03-01."
  defdelegate looks_like(arg1), to: PaymentProviders.Key

  @deprecated "Use PaymentProviders.Key. Removed after 2027-03-01."
  defdelegate mode(arg1), to: PaymentProviders.Key
end
