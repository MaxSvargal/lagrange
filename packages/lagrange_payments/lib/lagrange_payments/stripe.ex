defmodule LagrangePayments.Stripe do
  @moduledoc "Deprecated: `PaymentProviders.Stripe`, kept until 2027-03-01."
  @moduledoc tier: :internal

  @type line() :: PaymentProviders.Stripe.line()

  @type mode() :: PaymentProviders.Stripe.mode()

  @type order() :: PaymentProviders.Stripe.order()

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate charge_intent(arg1, arg2, arg3, arg4, arg5, arg6), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate create_session(arg1, arg2, arg3), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate create_session(arg1, arg2, arg3, arg4), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate from_stripe(arg1, arg2), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate mode(), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate refund(arg1, arg2, arg3), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate request_options(arg1), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate retrieve_intent(arg1), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate retrieve_refund(arg1), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate retrieve_session(arg1), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate to_stripe(arg1, arg2), to: PaymentProviders.Stripe

  @deprecated "Use PaymentProviders.Stripe. Removed after 2027-03-01."
  defdelegate version(), to: PaymentProviders.Stripe
end
