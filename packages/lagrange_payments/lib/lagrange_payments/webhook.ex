defmodule LagrangePayments.Webhook do
  @moduledoc "Deprecated: `PaymentProviders.Webhook`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @type error() :: PaymentProviders.Webhook.error()

  @deprecated "Use PaymentProviders.Webhook. Removed after 2027-03-01."
  defdelegate sign(arg1, arg2), to: PaymentProviders.Webhook

  @deprecated "Use PaymentProviders.Webhook. Removed after 2027-03-01."
  defdelegate sign(arg1, arg2, arg3), to: PaymentProviders.Webhook

  @deprecated "Use PaymentProviders.Webhook. Removed after 2027-03-01."
  defdelegate verify(arg1, arg2, arg3), to: PaymentProviders.Webhook

  @deprecated "Use PaymentProviders.Webhook. Removed after 2027-03-01."
  defdelegate verify(arg1, arg2, arg3, arg4), to: PaymentProviders.Webhook
end
