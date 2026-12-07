defmodule MyAppWeb.BillingHTML do
  use MyAppWeb, :html

  alias MyApp.Billing.Plans

  def show(assigns) do
    ~H"""
    <main data-generated="billing" style="max-width:48rem;margin:2rem auto;padding:0 1rem">
      <h1>Billing</h1>
      <MyAppWeb.AuthHTML.errors errors={@errors} />
      <p id="billing-status">{status(@subscription, @plan)}</p>
      <div :if={@manager?} style="display:flex;gap:.5rem;flex-wrap:wrap">
        <form :if={cancellable?(@subscription)} method="post" action="/billing/cancel">
          <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
          <button type="submit">Cancel subscription</button>
        </form>
        <form
          :for={plan <- @plans}
          :if={Plans.paid?(plan) && plan["name"] != @plan["name"]}
          method="post"
          action={if running?(@subscription), do: "/billing/change", else: "/billing/subscribe"}
        >
          <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
          <input type="hidden" name="plan" value={plan["name"]} />
          <button type="submit">{if running?(@subscription), do: "Switch to", else: "Subscribe to"} {Plans.title(plan)}</button>
        </form>
        <a :if={!running?(@subscription)} href="/pricing">See the plans</a>
      </div>
      <section :if={@notices != []}>
        <h2>Messages</h2>
        <ul id="billing-notices">
          <li :for={notice <- @notices}>
            {notice.text} <a :if={notice.link && notice.link != "/billing"} href={notice.link}>Open</a>
          </li>
        </ul>
      </section>
      <section>
        <h2>Receipts</h2>
        <ul id="receipts">
          <li :for={charge <- @receipts}>
            {day(charge.paid_at)}: {MyAppWeb.Checkout.price(charge.amount, charge.currency)}, {charge.plan} plan
          </li>
        </ul>
        <p :if={@receipts == []}>No payments yet.</p>
      </section>
    </main>
    """
  end

  defp running?(%{state: state}), do: state in [:trialing, :active, :past_due]
  defp running?(_subscription), do: false

  defp cancellable?(%{cancel_at_period_end: false} = subscription), do: running?(subscription)
  defp cancellable?(_subscription), do: false

  defp status(%{state: :trialing} = s, plan),
    do: "Your #{Plans.title(plan)} trial runs until #{day(s.current_period_end)}."

  defp status(%{cancel_at_period_end: true, state: state} = s, plan)
       when state in [:active, :past_due],
       do:
         "Your #{Plans.title(plan)} plan is cancelled. It lasts until #{day(s.current_period_end)}, and nothing more is charged."

  defp status(%{state: :active, next_plan: next} = s, plan) when is_binary(next),
    do:
      "Your #{Plans.title(plan)} plan lasts until #{day(s.current_period_end)}, then moves to #{Plans.title(Plans.get(next) || %{"name" => next})}."

  defp status(%{state: :active} = s, plan),
    do: "Your #{Plans.title(plan)} plan renews on #{day(s.current_period_end)}."

  defp status(%{state: :past_due} = s, plan),
    do:
      "Your last payment for the #{Plans.title(plan)} plan did not go through. " <>
        "You keep the plan until #{day(PaymentProviders.Renewal.lapses_at(s.current_period_end))} while we retry."

  defp status(%{state: :lapsed}, plan),
    do:
      "Your subscription lapsed, so you are on the #{Plans.title(plan)} plan. Your records are kept."

  defp status(_subscription, plan), do: "You are on the #{Plans.title(plan)} plan."

  defp day(%DateTime{} = at), do: Calendar.strftime(at, "%B %-d, %Y")
  defp day(_at), do: ""
end
