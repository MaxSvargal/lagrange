defmodule MyAppWeb.SubscribersController do
  @moduledoc "The owner's list of subscriptions."

  use MyAppWeb, :controller

  def index(conn, _params),
    do: render(conn, :index, subscriptions: MyApp.Billing.Subscriptions.all())
end
