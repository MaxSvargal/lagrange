defmodule MyAppWeb.BillingNotice do
  @moduledoc "The banner that tells a subscriber their payment failed, their subscription lapsed or their trial ended."

  use Phoenix.Component

  alias MyApp.Billing.Subscriptions

  attr :who, :any, default: nil

  def banner(assigns) do
    assigns = assign(assigns, :notice, notice(assigns.who))

    ~H"""
    <aside
      :if={@notice}
      id="billing-notice"
      role="status"
      style="background:#fff4e5;border-bottom:1px solid #f0c36d;padding:.5rem 1rem;font-size:.875rem"
    >
      {@notice.text} <a href={@notice.link}>{@notice.label}</a>
    </aside>
    """
  end

  defp notice(who) do
    with subscriber when is_binary(subscriber) <- Subscriptions.subscriber(who),
         %{state: state} = subscription when state in [:past_due, :lapsed, :canceled] <-
           Subscriptions.current(subscriber) do
      latest = List.first(Subscriptions.notices(subscriber))
      shown(subscription, latest)
    else
      _nothing -> nil
    end
  rescue
    _unavailable -> nil
  end

  defp shown(%{state: :past_due}, %{kind: :action} = notice),
    do: %{text: notice.text, link: notice.link, label: "Confirm the payment"}

  defp shown(%{state: :past_due}, notice),
    do: %{
      text: text(notice, "Your last payment did not go through."),
      link: "/billing",
      label: "Update your payment"
    }

  defp shown(%{state: :lapsed}, notice),
    do: %{text: text(notice, "Your subscription lapsed."), link: "/billing", label: "Renew"}

  defp shown(%{state: :canceled}, %{kind: :trial_ended} = notice),
    do: %{text: notice.text, link: "/pricing", label: "Subscribe"}

  defp shown(_subscription, _notice), do: nil

  defp text(%{text: text}, _default), do: text
  defp text(_none, default), do: default
end
