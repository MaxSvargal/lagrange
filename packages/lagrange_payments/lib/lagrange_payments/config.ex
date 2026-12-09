defmodule LagrangePayments.Config do
  @moduledoc "Deprecated: `PaymentProviders.Config`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @deprecated "Use PaymentProviders.Config. Removed after 2027-03-01."
  defdelegate get(arg1, arg2), to: PaymentProviders.Config

  @deprecated "Use PaymentProviders.Config. Removed after 2027-03-01."
  defdelegate get(arg1, arg2, arg3), to: PaymentProviders.Config

  @deprecated "Use PaymentProviders.Config. Removed after 2027-03-01."
  defdelegate get_env(arg1), to: PaymentProviders.Config

  @deprecated "Use PaymentProviders.Config. Removed after 2027-03-01."
  defdelegate get_env(arg1, arg2), to: PaymentProviders.Config
end
