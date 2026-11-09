defmodule LagrangeWeb.Auth.SignInRefusalTest do
  @moduledoc "A refused sign-in says nothing about whether the account exists (`accounts/FR-064`)."
  # protects: a sign-in refusal that tells an unknown address from a wrong password
  # Sync: named_process -- the sign-in throttle's counter is one named table.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import Phoenix.ConnTest

  alias Lagrange.Platform.TestSupport.Generators

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    start_supervised!({LagrangeWeb.Auth.Throttle.Counter, clean_period: :timer.minutes(1)})
    :ok
  end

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

  # What the person is told, and what the browser keeps. The form gives
  # back the address the person typed, so it reads as a placeholder.
  defp answer(conn, typed) do
    %{
      status: conn.status,
      location: Plug.Conn.get_resp_header(conn, "location"),
      flash: Map.new(conn.assigns[:flash] || %{}, fn {k, v} -> {k, mask(v, typed)} end),
      body: mask(conn.resp_body, typed)
    }
  end

  defp mask(text, typed) when is_binary(text), do: String.replace(text, typed, "<typed>")
  defp mask(other, _typed), do: other

  defp session?(conn), do: Plug.Conn.get_session(conn, "user_token") != nil

  @tag scenario: "accounts/FR-064/S1"
  test "an unknown address and a wrong password answer alike" do
    {user, _password} = Generators.Accounts.confirmed_user()
    unknown = "nobody-#{System.unique_integer([:positive])}@example.com"

    known = to_string(user.email)
    wrong_password = sign_in(known, "not the password at all")
    unknown_address = sign_in(unknown, "not the password at all")

    assert answer(wrong_password, known) == answer(unknown_address, unknown)
    assert wrong_password.assigns.flash |> Map.values() |> Enum.any?(&(&1 =~ "Incorrect"))
    refute session?(wrong_password)
    refute session?(unknown_address)
  end
end
