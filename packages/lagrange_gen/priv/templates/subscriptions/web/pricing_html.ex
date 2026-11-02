defmodule MyAppWeb.PricingHTML do
  use MyAppWeb, :html

  alias MyApp.Billing.Plans

  def index(assigns) do
    ~H"""
    <main data-generated="pricing" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
      <h1>Plans</h1>
      <p :if={!@signed_in?}><a href="/sign-in">Sign in</a> to subscribe.</p>
      <div style="display:flex;gap:1rem;flex-wrap:wrap">
        <section
          :for={plan <- @plans}
          id={"plan-#{plan["name"]}"}
          style="flex:1 1 14rem;border:1px solid #ddd;border-radius:.5rem;padding:1rem"
        >
          <h2>{Plans.title(plan)}</h2>
          <p :if={Plans.paid?(plan)}>
            {MyAppWeb.Checkout.price(plan["price"], Plans.currency(plan))} a {Plans.interval(plan)}{if Plans.per_member?(plan), do: " per member"}
          </p>
          <p :if={!Plans.paid?(plan)}>Free</p>
          <p :if={@current == plan["name"]}><strong>Your plan</strong></p>
          <ul>
            <li :for={{key, limit} <- plan["limits"] || %{}}>Up to {limit} {key}</li>
          </ul>
          <div :if={@signed_in? && Plans.paid?(plan) && @current != plan["name"]} style="display:flex;gap:.5rem;flex-wrap:wrap">
            <form method="post" action="/billing/subscribe">
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <input type="hidden" name="plan" value={plan["name"]} />
              <button type="submit">Subscribe</button>
            </form>
            <form :if={@trial? && Plans.trial_days(plan) > 0} method="post" action="/billing/trial">
              <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
              <input type="hidden" name="plan" value={plan["name"]} />
              <button type="submit">Start trial</button>
            </form>
          </div>
          <p :if={@trial? && Plans.trial_days(plan) > 0}>{Plans.trial_days(plan)} days free, no card needed.</p>
        </section>
      </div>
    </main>
    """
  end
end
