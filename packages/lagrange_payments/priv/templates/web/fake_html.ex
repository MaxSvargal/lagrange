defmodule MyAppWeb.FakePaymentHTML do
  use MyAppWeb, :html

  def show(assigns) do
    ~H"""
    <main class="fake-payment">
      <h1>Test payment</h1>
      <p class="payment-notice test-mode" role="note">Test mode: no real payment is taken.</p>
      <p class="amount">{MyAppWeb.Checkout.price(@payment.amount, @payment.currency)}</p>
      <form :if={@payment.status == :pending} action={"/payments/fake/" <> @payment.ref} method="post">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <button type="submit" name="outcome" value="pay">Pay</button>
        <button type="submit" name="outcome" value="cancel">Cancel</button>
      </form>
      <p :if={@payment.status != :pending}>This payment is {@payment.status}.</p>
    </main>
    """
  end
end
