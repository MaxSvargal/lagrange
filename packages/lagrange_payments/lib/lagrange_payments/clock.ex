defmodule LagrangePayments.Clock do
  @moduledoc "Deprecated: the fake provider's clock, `PaymentProviders.Providers.Fake`, kept until 2027-03-01."
  @moduledoc tier: :public

  @deprecated "Use PaymentProviders.Providers.Fake.now/0. Removed after 2027-03-01."
  defdelegate now(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake.clock_offset/0. Removed after 2027-03-01."
  defdelegate offset(), to: PaymentProviders.Providers.Fake, as: :clock_offset

  @deprecated "Use PaymentProviders.Providers.Fake.movable?/0. Removed after 2027-03-01."
  defdelegate movable?(), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake.travel/1. Removed after 2027-03-01."
  defdelegate travel(seconds), to: PaymentProviders.Providers.Fake

  @deprecated "Use PaymentProviders.Providers.Fake.reset_clock/0. Removed after 2027-03-01."
  defdelegate reset(), to: PaymentProviders.Providers.Fake, as: :reset_clock
end
