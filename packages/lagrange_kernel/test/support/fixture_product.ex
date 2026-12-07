defmodule Lagrange.Platform.Test.FixtureProduct do
  @moduledoc "The product the platform's tests serve (`platform/FR-035`)."
  use Lagrange.Product

  identity do
    name("Fixture")
    theme(:fixture)
    currency(:usd)
  end

  notifications do
    subject(:report_failed, sender: Lagrange.Platform.Test.FixtureProduct.Sender)
    subject(:report_ready, sender: Lagrange.Platform.Test.FixtureProduct.Sender)
  end

  guidance do
    kind(:outline)
    kind(:draft)
    kind(:review)
    kind(:sign_off)
    kind(:handover)
  end

  meters do
    meter(:input_tokens, unit: :token)
    meter(:output_tokens, unit: :token)
    meter(:cached_input_tokens, unit: :token)
    meter(:cache_creation_tokens, unit: :token)
    meter(:reasoning_tokens, unit: :token)
    meter(:image_output_tokens, unit: :token)
    meter(:requests, unit: :request)
    meter(:embedding_tokens, unit: :token)
    meter(:reserved_memory, unit: :megabyte)
  end

  inbound do
    source(:telegram, verifier: Lagrange.Accounts.Notification.Telegram.Updates)
  end

  integrations do
    direction(:pager, adapter: Lagrange.Platform.TestSupport.Pager)
    provider(:pager_gw, direction: :pager, adapter: Lagrange.Platform.TestSupport.PagerGateway)

    provider(:fake_sms,
      direction: :sms,
      adapter: Lagrange.Integrations.Providers.Stub,
      stub?: true
    )

    provider(:smtp, direction: :mail, adapter: Lagrange.Integrations.Providers.Smtp)

    provider(:fake_payments,
      direction: :payments,
      adapter: Lagrange.Integrations.Providers.Stub,
      stub?: true
    )

    provider(:stripe,
      direction: :payments,
      adapter: Lagrange.Integrations.Providers.Payments.Stripe
    )

    provider(:tochka,
      direction: :payments,
      adapter: Lagrange.Integrations.Providers.Payments.Tochka
    )

    provider(:ruble_pay, direction: :payments, adapter: Lagrange.Platform.TestSupport.RublePay)
    provider(:dollar_pay, direction: :payments, adapter: Lagrange.Platform.TestSupport.DollarPay)
  end

  capabilities do
    capability(:report_hosting)
  end

  locales do
    locale(:ru,
      name: "\u{0420}\u{0443}\u{0441}\u{0441}\u{043A}\u{0438}\u{0439}",
      english: "Russian"
    )
  end
end

defmodule Lagrange.Platform.Test.FixtureProduct.Sender do
  @moduledoc "The sender of the fixture product's notification subjects."
end
