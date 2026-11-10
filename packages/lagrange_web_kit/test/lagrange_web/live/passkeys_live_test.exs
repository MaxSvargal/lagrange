defmodule LagrangeWeb.Live.PasskeysLiveTest do
  @moduledoc "The passkeys page returns to the page it was opened from (`web-shell/FR-439`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias Lagrange.Platform.TestSupport.Generators

  @endpoint LagrangeWebKit.TestEndpoint

  defp back_link(return_to) do
    {user, _password} = Generators.Accounts.confirmed_user()

    conn =
      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)

    {:ok, _view, html} =
      live(conn, "/account/passkeys?" <> URI.encode_query(%{"return_to" => return_to}))

    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("header a")
    |> LazyHTML.attribute("href")
    |> List.first()
  end

  @tag scenario: "web-shell/FR-439/S1"
  test "the back link is the chat the page was opened from" do
    assert back_link("/workspace/studio?project=P&conversation=C") ==
             "/workspace/studio?project=P&conversation=C"
  end

  @tag scenario: "web-shell/FR-439/S2"
  test "another site is not a destination" do
    for elsewhere <- ["https://elsewhere.example/", "//elsewhere.example/", "/elsewhere"] do
      assert back_link(elsewhere) == "/workspace/studio"
    end
  end

  @tag scenario: "web-shell/FR-439/S2"
  test "a link without return_to goes to the studio" do
    {user, _password} = Generators.Accounts.confirmed_user()

    conn =
      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)

    {:ok, _view, html} = live(conn, "/account/passkeys")
    assert html =~ ~s(href="/workspace/studio")
  end
end
