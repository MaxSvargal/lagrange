defmodule LagrangePayments.BodyReader do
  @moduledoc "Deprecated: `PaymentProviders.BodyReader`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @deprecated "Use PaymentProviders.BodyReader. Removed after 2027-03-01."
  defdelegate read_body(arg1, arg2, arg3), to: PaymentProviders.BodyReader
end
