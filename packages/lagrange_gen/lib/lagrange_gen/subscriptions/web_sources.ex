defmodule LagrangeGen.Subscriptions.WebSources do
  @moduledoc """
  The routes and guide the `subscriptions` item adds, written for `my_app`.
  """

  def routes do
    """

        get "/pricing", PricingController, :index
        get "/billing", BillingController, :show
        post "/billing/subscribe", BillingController, :subscribe
        post "/billing/trial", BillingController, :trial
        post "/billing/cancel", BillingController, :cancel
        post "/billing/change", BillingController, :change
        get "/billing/return", BillingController, :return
        get "/billing/pay/:id", BillingController, :pay
        get "/export/:table", ExportController, :show\
    """
  end

  def guide do
    """

    ## Subscriptions

    The plan's `"plans"` are on sale at `/pricing`; each subscriber (the
    organization, or the account without organizations) manages theirs at
    `/billing`. `MyApp.Billing.Plans` reads the plans from `.lagrange/plan.json`
    when it compiles.

    - What a plan grants and allows is enforced on the server:
      `MyApp.Accounts.Checks.Entitled` on every scoped write and
      `MyApp.Accounts.Changes.Within` on creates, which counts with the
      subscriber's row locked. Never check a plan only in a page.
    - A refusal names the plan that allows the operation and links to
      `/pricing`, or to `/billing` to renew a lapsed subscription.
    - Renewals run from the `:renew` AshOban trigger on
      `MyApp.Billing.Subscription`; each period has one charge row and one
      provider key per attempt, so nothing is charged twice.
    - Records are never removed when a plan changes, is cancelled or lapses:
      they stay readable and exportable at `/export/<table>`.
    - With the fake provider, `/payments/fake/clock` moves the renewals
      clock ahead.
    """
  end
end
