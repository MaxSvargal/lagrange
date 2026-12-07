defmodule MyAppWeb.FakePaymentController do
  @moduledoc "The fake provider's payment page: pays or cancels a test payment, then returns."

  use MyAppWeb, :controller

  alias PaymentProviders.Notification
  alias PaymentProviders.Providers.Fake

  def show(conn, %{"ref" => ref}) do
    case Fake.get(ref) do
      {:ok, payment} -> render(conn, :show, payment: payment)
      :error -> send_resp(conn, 404, "")
    end
  end

  def create(conn, %{"ref" => ref} = params) do
    settled = if params["outcome"] == "pay", do: Fake.pay(ref), else: Fake.cancel(ref)

    case settled do
      {:ok, payment} ->
        Notification.confirm(Fake, ref, MyApp.Payments.orders())
        redirect(conn, external: payment.return_url)

      :error ->
        send_resp(conn, 404, "")
    end
  end
end
