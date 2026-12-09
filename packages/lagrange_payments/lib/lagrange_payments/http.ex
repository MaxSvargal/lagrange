defmodule LagrangePayments.Http do
  @moduledoc "Deprecated: `PaymentProviders.Http`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @type error() :: PaymentProviders.Http.error()

  @type kind() :: PaymentProviders.Http.kind()

  @deprecated "Use PaymentProviders.Http. Removed after 2027-03-01."
  defdelegate kind(arg1), to: PaymentProviders.Http

  @deprecated "Use PaymentProviders.Http. Removed after 2027-03-01."
  defdelegate request(arg1, arg2, arg3), to: PaymentProviders.Http

  @deprecated "Use PaymentProviders.Http. Removed after 2027-03-01."
  defdelegate request(arg1, arg2, arg3, arg4), to: PaymentProviders.Http
end
