defmodule MyAppWeb.PricingController do
  use MyAppWeb, :controller

  alias MyApp.Billing.Subscriptions

  def index(conn, _params) do
    who = conn.assigns[:who]
    subscriber = Subscriptions.subscriber(who)
    subscription = Subscriptions.current(subscriber)

    render(conn, :index,
      plans: Subscriptions.pricing(),
      current: Subscriptions.plan(subscriber)["name"],
      trial?: Subscriptions.trial?(subscription),
      signed_in?: is_binary(subscriber)
    )
  end
end
