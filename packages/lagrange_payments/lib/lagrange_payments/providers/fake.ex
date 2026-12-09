defmodule LagrangePayments.Providers.Fake do
  @moduledoc "Deprecated: `PaymentProviders.Providers.Fake`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate cancel(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate charge(arg1, arg2, arg3), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate charges(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate clock_offset(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate configured?(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate currencies(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate fail_next(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate get(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate hosts(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate id(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate mode(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate movable?(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate name(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate next_charges(arg1, arg2), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate notification(arg1, arg2, arg3), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate notifies?(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate now(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate pay(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate payment(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate refund(arg1, arg2, arg3), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate refund_status(arg1), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate refused_status(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate reset(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate reset_clock(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate secrets(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3, arg4), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake. Removed after 2027-03-01."
  defdelegate travel(arg1), to: PaymentProviders.Providers.Fake
end
