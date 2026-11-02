defmodule MyAppWeb.PaymentSettingsHTML do
  use MyAppWeb, :html

  def show(assigns) do
    ~H"""
    <main class="payment-settings">
      <h1>Payments</h1>
      <p :if={@fake} class="payment-notice test-mode" role="note">
        While no provider is set up, the checkout takes test payments on this site's own page.
      </p>
      <section :for={provider <- @providers} class="provider" id={"provider-#{provider.id}"}>
        <h2>{provider.name}</h2>
        <p :if={not provider.configured} class="not-set-up">
          Not set up: the checkout does not offer {provider.name} until its secrets are set.
        </p>
        <p :if={provider.mode == :test} class="test-mode">Test mode: no real payment is taken.</p>
        <p :if={provider.mode == :live} class="live">Taking real payments.</p>
        <p>Currencies: {provider.currencies}</p>
        <ul class="secrets">
          <li :for={{name, set} <- provider.secrets}>
            <code>{name}</code>: {if set, do: "set", else: "not set"}
          </li>
        </ul>
        <p>
          Notifications go to <code class="notification-url">{provider.notification_url}</code>.
        </p>
        <p :if={provider.id == "yookassa"} class="notification-hint">
          Enter this address under HTTP notifications in your YooKassa account. Until it
          is set there, an order is confirmed only when the buyer returns to this site.
        </p>
        <p :if={provider.id == "stripe"} class="notification-hint">
          Until <code>STRIPE_WEBHOOK_SECRET</code> is set, an order is confirmed only when
          the buyer returns to this site.
        </p>
        <p :if={provider.id == "yookassa"}>
          Receipt VAT code: {@vat_code || "not set, so no receipt is sent"}
        </p>
      </section>
    </main>
    """
  end
end
