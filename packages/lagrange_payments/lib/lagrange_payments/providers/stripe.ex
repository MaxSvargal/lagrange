defmodule LagrangePayments.Providers.Stripe do
  @moduledoc "Deprecated: `PaymentProviders.Providers.Stripe`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate charge(arg1, arg2, arg3), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate config(arg1), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate configured?(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate credential_fields(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate currencies(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate events(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate hosts(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate id(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate mode(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate name(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate notification(arg1, arg2, arg3), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate payment(arg1), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate refund(arg1, arg2, arg3), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate refund_status(arg1), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate refused_status(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate secrets(), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3), to: PaymentProviders.Providers.Stripe

  @deprecated "Use PaymentProviders.Providers.Stripe. Removed after 2027-03-01."
  defdelegate start(arg1, arg2, arg3, arg4), to: PaymentProviders.Providers.Stripe
end
