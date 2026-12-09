defmodule LagrangePayments.Fake.Checkout do
  @moduledoc "Deprecated: `PaymentProviders.Fake.Checkout`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Fake.Checkout. Removed after 2027-03-01."
  defdelegate call(arg1, arg2), to: PaymentProviders.Fake.Checkout

  @deprecated "Use PaymentProviders.Fake.Checkout. Removed after 2027-03-01."
  defdelegate init(arg1), to: PaymentProviders.Fake.Checkout
end
