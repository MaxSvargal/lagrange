defmodule LagrangePayments.Fake do
  @moduledoc "Deprecated: `PaymentProviders.Fake`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate answer_next_refund(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate call(arg1, arg2), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate checkout_at(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate decline_next(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate deliver(arg1, arg2), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate deliver_to(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate event(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate event(arg1, arg2), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate init(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate intents(), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate pay(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate process(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate refunds(), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate reset(), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate session(arg1), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate sessions(), to: PaymentProviders.Fake

  @deprecated "Use PaymentProviders.Fake. Removed after 2027-03-01."
  defdelegate settle(arg1), to: PaymentProviders.Fake
end
