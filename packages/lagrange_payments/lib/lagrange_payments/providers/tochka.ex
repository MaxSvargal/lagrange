defmodule LagrangePayments.Providers.Tochka do
  @moduledoc "Deprecated: `PaymentProviders.Providers.Tochka`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate config(arg1), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate configured?(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate credential_fields(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate currencies(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate hosts(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate id(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate mode(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate name(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate notification(arg1, arg2, arg3), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate notifies?(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate payment(arg1), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate receipts?(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate refund(arg1, arg2, arg3), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate refund_status(arg1), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate refused_status(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate secrets(), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3), to: PaymentProviders.Providers.Tochka

  @deprecated "Use PaymentProviders.Providers.Tochka. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3, arg4), to: PaymentProviders.Providers.Tochka
end
