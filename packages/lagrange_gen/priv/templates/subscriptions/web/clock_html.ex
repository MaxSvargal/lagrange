defmodule MyAppWeb.FakeClockHTML do
  use MyAppWeb, :html

  def show(assigns) do
    ~H"""
    <main class="fake-clock" style="max-width:40rem;margin:2rem auto;padding:0 1rem">
      <h1>Test clock</h1>
      <p class="payment-notice test-mode" role="note">
        Test mode: renewals read this clock. It is now {Calendar.strftime(@now, "%B %-d, %Y %H:%M")} UTC.
      </p>
      <form method="post" action="/payments/fake/clock">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <input type="hidden" name="by" value="day" />
        <button type="submit">Move a day ahead</button>
      </form>
      <form method="post" action="/payments/fake/clock">
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <input type="hidden" name="by" value="month" />
        <button type="submit">Move a month ahead</button>
      </form>
      <p>Renewals that come due run within a minute.</p>
    </main>
    """
  end
end
