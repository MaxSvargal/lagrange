defmodule LagrangePayments.Providers.YooKassa do
  @moduledoc "Deprecated: `PaymentProviders.Providers.YooKassa`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate charge(arg1, arg2, arg3), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate config(arg1), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate configured?(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate credential_fields(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate currencies(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate from_yookassa?(arg1), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate hosts(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate id(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate mode(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate name(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate notification(arg1, arg2, arg3), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate payment(arg1), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate receipt(arg1), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate receipts?(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate refund(arg1, arg2, arg3), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate refund_status(arg1), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate refused_status(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate secrets(), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3), to: PaymentProviders.Providers.YooKassa

  @deprecated "Use PaymentProviders.Providers.YooKassa. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3, arg4), to: PaymentProviders.Providers.YooKassa
end
