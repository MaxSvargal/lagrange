defmodule MyAppWeb.SubscribersHTML do
  use MyAppWeb, :html

  def index(assigns) do
    ~H"""
    <main data-generated="subscribers" style="max-width:56rem;margin:2rem auto;padding:0 1rem">
      <h1>Subscriptions</h1>
      <p :if={@subscriptions == []}>Nobody has subscribed yet.</p>
      <table :if={@subscriptions != []}>
        <thead>
          <tr><th>Subscriber</th><th>Plan</th><th>State</th><th>Period ends</th><th>Failed payments</th></tr>
        </thead>
        <tbody>
          <tr :for={subscription <- @subscriptions}>
            <td>{subscription.subscriber_id}</td>
            <td>{subscription.plan}</td>
            <td>{subscription.state}</td>
            <td>{subscription.current_period_end && Calendar.strftime(subscription.current_period_end, "%Y-%m-%d")}</td>
            <td>{subscription.failures}</td>
          </tr>
        </tbody>
      </table>
    </main>
    """
  end
end
