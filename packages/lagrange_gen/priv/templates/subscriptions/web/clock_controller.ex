defmodule MyAppWeb.FakeClockController do
  @moduledoc "Moves the fake provider's clock, so renewals can be tried without waiting. Only while the fake provider alone is on (`PaymentProviders.Providers.Fake.movable?/0`)."

  use MyAppWeb, :controller

  alias PaymentProviders.Providers.Fake, as: Clock

  @day 86_400

  def show(conn, _params) do
    if Clock.movable?(),
      do: render(conn, :show, now: Clock.now()),
      else: send_resp(conn, 404, "")
  end

  def create(conn, params) do
    if Clock.movable?() do
      days = if params["by"] == "month", do: 31, else: 1
      Clock.travel(days * @day)
      redirect(conn, to: "/payments/fake/clock")
    else
      send_resp(conn, 404, "")
    end
  end
end
