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

  defp bytes(b64), do: Base.url_decode64!(b64, padding: false)

  defp with_passkey do
    {user, _password} = Generators.Accounts.confirmed_user()
    soft = Lagrange.Test.SoftAuthenticator.new(user_handle: user.id)

    {:ok, %{"challengeId" => id, "publicKey" => options}} =
      Lagrange.Accounts.passkey_registration(user)

    {:ok, rp} = Lagrange.Passkeys.relying_party(:studio)

    response =
      Lagrange.Test.SoftAuthenticator.attestation(soft, bytes(options["challenge"]),
        origin: rp.origin,
        rp_id: rp.id
      )

    {:ok, passkey} = Lagrange.Accounts.register_passkey(id, response, actor: user)

    conn =
      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)

    {:ok, view, _html} = live(conn, "/account/passkeys")
    {view, passkey}
  end

  @tag scenario: "accounts/FR-029/S1"
  test "a person adds, is told why a ceremony failed, renames and removes a passkey" do
    {view, passkey} = with_passkey()

    view |> element("#passkeys-add") |> render_click()
    assert_push_event(view, "passkey:create", %{"challengeId" => _id})

    render_hook(view, "passkey:failed", %{"name" => "InvalidStateError"})

    assert has_element?(
             view,
             "#passkeys-status",
             "No passkey was added: this device already has one here."
           )

    view
    |> form("#passkey-rename-#{passkey.id}", %{name: "Desk key"})
    |> render_submit()

    assert has_element?(view, "#passkeys-status", "Renamed to Desk key.")

    view |> element("button", "Remove") |> render_click()
    view |> element("#passkey-remove-confirm button", "Remove") |> render_click()
    assert has_element?(view, "#passkeys-status", "Removed Desk key.")
    refute has_element?(view, "#passkey-#{passkey.id}")
  end

  @tag scenario: "accounts/FR-029/S1"
  test "a browser that cannot create passkeys is told so" do
    {view, _passkey} = with_passkey()
    render_hook(view, "passkey:unsupported", %{})
    assert has_element?(view, "#passkeys-unsupported")
  end
end
