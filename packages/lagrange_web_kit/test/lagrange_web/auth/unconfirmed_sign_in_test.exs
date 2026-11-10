defmodule LagrangeWeb.Auth.UnconfirmedSignInTest do
  @moduledoc """
  The right password for an unconfirmed address waits and mails nothing
  (`accounts/FR-025`), and a new link is sent only on request within a limit
  (`accounts/FR-083`).
  """
  # Sync: named_process -- the throttle's counter is one named table.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import Phoenix.ConnTest

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Auth.IdentityForm
  alias LagrangeWeb.Auth.Throttle.Source

  @endpoint LagrangeWebKit.TestEndpoint

  defp sign_in(email, password) do
    build_conn(:post, "/auth/user/password/sign_in", %{
      "user" => %{"email" => email, "password" => password}
    })
    |> Plug.Test.init_test_session(%{})
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))
  end

  defp mails_to(address) do
    [worker: IdentityMail]
    |> all_enqueued()
    |> Enum.count(&(address in List.wrap(&1.args["to"])))
  end

  defp source, do: %Source{client: "client-#{System.unique_integer([:positive])}"}

  @tag scenario: "accounts/FR-025/S6"
  test "the right password for an unconfirmed address waits, starts no session and mails nothing" do
    {user, password} = Generators.Accounts.user()
    address = to_string(user.email)
    before = mails_to(address)

    conn = sign_in(address, password)

    assert Plug.Conn.get_session(conn, "user_token") == nil
    assert Plug.Conn.get_session(conn, "pending_identity") == address
    assert Plug.Conn.get_session(conn, "pending_unconfirmed") == true
    assert redirected_to(conn)
    assert mails_to(address) == before
  end

  @tag scenario: "accounts/FR-083/S1"
  test "a request mails one link, and the answer is the same for an address with no account" do
    {user, _password} = Generators.Accounts.user()
    address = to_string(user.email)
    before = mails_to(address)

    answer = IdentityForm.resend_confirmation(address, source())

    unknown =
      IdentityForm.resend_confirmation(
        "nobody-#{System.unique_integer([:positive])}@example.test",
        source()
      )

    assert answer == :ok
    assert unknown == answer
    assert mails_to(address) == before + 1
  end

  @tag scenario: "accounts/FR-083/S2"
  test "a second request inside a minute is refused with a wait and mails nothing" do
    {user, _password} = Generators.Accounts.user()
    address = to_string(user.email)
    client = source()

    assert :ok = IdentityForm.resend_confirmation(address, client)
    sent = mails_to(address)

    assert {:limited, seconds} = IdentityForm.resend_confirmation(address, client)
    assert seconds in 1..60
    assert mails_to(address) == sent
  end
end
