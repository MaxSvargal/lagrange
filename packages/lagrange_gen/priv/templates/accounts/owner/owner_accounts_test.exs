defmodule MyAppWeb.OwnerAccountsTest do
  use MyAppWeb.ConnCase, async: true

  import PhoenixTest

  require Ash.Query

  test "a visitor is asked for the password before the accounts" do
    assert build_conn() |> get("/owner/accounts") |> response(401)

    assert build_conn()
           |> post("/owner/accounts/#{Ash.UUID.generate()}/password", %{})
           |> response(401)
  end

  test "the owner sets a password: the person's session ends and the new password signs in" do
    email = "person-#{System.unique_integer([:positive])}@example.com"

    person =
      sign_up(email, "first-password") |> visit("/") |> assert_has("nav[data-generated=account]")

    user = user!(email)
    Phoenix.PubSub.subscribe(MyApp.PubSub, "users_sessions:#{user.id}")

    owner()
    |> visit("/owner/accounts")
    |> within("#account-#{user.id}", fn row ->
      row |> fill_in("New password", with: "second-password") |> click_button("Set password")
    end)
    |> assert_has("[data-generated=notice]", text: "pass the new password on to them yourself")

    assert_receive %Phoenix.Socket.Broadcast{event: "disconnect"}
    person |> visit("/") |> assert_has("nav[data-generated=sign-in]")
    sign_in(email, "first-password") |> assert_has("[data-generated=errors]")
    sign_in(email, "second-password") |> visit("/") |> assert_has("nav[data-generated=account]")
  end

  test "a short password is refused on the page, and the old one still signs in" do
    email = "person-#{System.unique_integer([:positive])}@example.com"
    sign_up(email, "first-password")
    user = user!(email)

    owner()
    |> visit("/owner/accounts")
    |> within("#account-#{user.id}", fn row ->
      row |> fill_in("New password", with: "short") |> click_button("Set password")
    end)
    |> assert_has("#account-#{user.id} [data-generated=errors]", text: "at least 8 characters")

    sign_in(email, "first-password") |> visit("/") |> assert_has("nav[data-generated=account]")
  end

  defp user!(email) do
    MyApp.Accounts.User
    |> Ash.Query.filter(email == ^email)
    |> Ash.read_one!(context: %{owner_area: true})
  end

  defp owner do
    as_owner(build_conn(), :my_app)
  end

  defp sign_up(email, password), do: submit_as(email, password, "/sign-up", "Sign up")

  defp sign_in(email, password), do: submit_as(email, password, "/sign-in", "Sign in")

  defp submit_as(email, password, path, button) do
    build_conn()
    |> visit(path)
    |> fill_in("Email", with: email)
    |> fill_in("Password", with: password)
    |> click_button(button)
  end
end
