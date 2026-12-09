defmodule LagrangePayments.Notification do
  @moduledoc "Deprecated: `PaymentProviders.Notification`, kept until 2027-03-01."
  @moduledoc tier: :public

  @type orders() :: PaymentProviders.Notification.orders()

  @type outcome() :: PaymentProviders.Notification.outcome()

  @deprecated "Use PaymentProviders.Notification. Removed after 2027-03-01."
  defdelegate confirm(arg1, arg2, arg3), to: PaymentProviders.Notification

  @deprecated "Use PaymentProviders.Notification. Removed after 2027-03-01."
  defdelegate handle(arg1, arg2, arg3), to: PaymentProviders.Notification

  @deprecated "Use PaymentProviders.Notification. Removed after 2027-03-01."
  defdelegate handle(arg1, arg2, arg3, arg4), to: PaymentProviders.Notification

  @deprecated "Use PaymentProviders.Notification. Removed after 2027-03-01."
  defdelegate matches?(arg1, arg2), to: PaymentProviders.Notification
end
