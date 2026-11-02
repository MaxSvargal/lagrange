defmodule MyAppWeb.BillingController do
  use MyAppWeb, :controller

  alias MyApp.Billing.Subscriptions

  @no_page "Your bank asks you to confirm this payment, but gave no page to do it here. " <>
             "Approve it in your bank's app if it asked you to, then come back to this page."

  def show(conn, _params), do: subscriber(conn, &page(&1, &2, []))

  def subscribe(conn, %{"plan" => plan}) do
    manager(conn, fn conn, subscriber ->
      conn |> go(Subscriptions.subscribe(subscriber, plan, origin(conn)), subscriber)
    end)
  end

  def trial(conn, %{"plan" => plan}) do
    manager(conn, fn conn, subscriber ->
      go(conn, Subscriptions.trial(subscriber, plan), subscriber)
    end)
  end

  def cancel(conn, _params) do
    manager(conn, fn conn, subscriber ->
      go(conn, Subscriptions.cancel(subscriber), subscriber)
    end)
  end

  def change(conn, %{"plan" => plan}) do
    manager(conn, fn conn, subscriber ->
      go(conn, Subscriptions.change(subscriber, plan), subscriber)
    end)
  end

  def return(conn, params) do
    subscriber(conn, fn conn, subscriber ->
      go(conn, Subscriptions.confirm_charge(subscriber, to_string(params["charge"])), subscriber)
    end)
  end

  def pay(conn, %{"id" => id}) do
    subscriber(conn, fn conn, subscriber ->
      case Subscriptions.pay_url(subscriber, id) do
        nil -> redirect(conn, to: "/billing")
        :no_page -> page(conn, subscriber, [@no_page])
        "/" <> _path = url -> redirect(conn, to: url)
        url -> redirect(conn, external: url)
      end
    end)
  end

  defp go(conn, {:redirect, "/" <> _path = url}, _subscriber), do: redirect(conn, to: url)

  defp go(conn, {:redirect, url}, _subscriber) when is_binary(url),
    do: redirect(conn, external: url)

  defp go(conn, {:redirect, _none}, subscriber), do: page(conn, subscriber, [@no_page])

  defp go(conn, {:error, message}, subscriber) when is_binary(message),
    do: page(conn, subscriber, [message])

  defp go(conn, {:error, _error}, subscriber),
    do: page(conn, subscriber, ["This could not be done. Please try again."])

  defp go(conn, _done, _subscriber), do: redirect(conn, to: "/billing")

  defp page(conn, subscriber, errors) do
    render(conn, :show,
      subscription: Subscriptions.current(subscriber),
      plan: Subscriptions.plan(subscriber),
      plans: Subscriptions.pricing(),
      receipts: Subscriptions.receipts(subscriber),
      notices: Enum.take(Subscriptions.notices(subscriber), 10),
      manager?: Subscriptions.manager?(conn.assigns.who),
      errors: errors
    )
  end

  defp subscriber(conn, act) do
    case Subscriptions.subscriber(conn.assigns[:who]) do
      nil -> redirect(conn, to: "/sign-in")
      subscriber -> act.(conn, subscriber)
    end
  end

  defp manager(conn, act) do
    subscriber(conn, fn conn, subscriber ->
      if Subscriptions.manager?(conn.assigns.who),
        do: act.(conn, subscriber),
        else: page(conn, subscriber, ["Only the owner can change this subscription."])
    end)
  end

  defp origin(conn) do
    scheme = forwarded(conn, "x-forwarded-proto") || Atom.to_string(conn.scheme)

    case forwarded(conn, "x-forwarded-host") do
      nil -> "#{scheme}://#{conn.host}#{port(scheme, conn.port)}"
      host -> "#{scheme}://#{host}"
    end
  end

  defp forwarded(conn, header) do
    case get_req_header(conn, header) do
      [value | _] -> value |> String.split(",") |> hd() |> String.trim()
      [] -> nil
    end
  end

  defp port("http", 80), do: ""
  defp port("https", 443), do: ""
  defp port(_scheme, port), do: ":#{port}"
end
