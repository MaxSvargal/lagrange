defmodule MyAppWeb.SubscribersTest do
  use MyAppWeb.ConnCase, async: true

  import PhoenixTest

  test "the owner sees each subscription with its plan and state", %{conn: conn} do
    subscriber = Ash.UUID.generate()
    {:ok, subscription} = MyApp.Billing.Subscriptions.open(subscriber)

    subscription
    |> Ash.Changeset.for_update(:advance, %{to: :active, plan: "listed-plan"})
    |> Ash.update!(authorize?: false)

    conn
    |> as_owner(:my_app)
    |> visit("/owner/subscribers")
    |> assert_has("tbody tr", text: subscriber)
    |> assert_has("tbody tr", text: "listed-plan")
    |> assert_has("tbody tr", text: "active")
  end

  test "a visitor is asked for the password before the subscriptions", %{conn: conn} do
    assert conn |> get("/owner/subscribers") |> response(401)
  end
end
