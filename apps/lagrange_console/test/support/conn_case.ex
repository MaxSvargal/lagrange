defmodule LagrangeConsoleWeb.ConnCase do
  @moduledoc "The console's conn case over the platform's test repo, with operator and user sessions."
  use LagrangeTestKit.ConnCase,
    repo: Lagrange.Platform.TestRepo,
    endpoint: LagrangeConsoleWeb.Endpoint,
    context: {LagrangeConsoleWeb.ConnCase, :context},
    imports: false

  using do
    quote do
      @endpoint LagrangeConsoleWeb.Endpoint

      use LagrangeConsoleWeb, :verified_routes
      import Plug.Conn
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest
      import LagrangeConsoleWeb.ConnCase, only: [operator_conn: 1, user_conn: 1]
    end
  end

  @password "a long enough operator password"

  @doc false
  def context(_tags), do: %{conn: Phoenix.ConnTest.build_conn()}

  def operator_conn(conn) do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, line} = Lagrange.Operators.Commands.create(email)
    [link] = Regex.run(~r{https?://\S+}, line)
    %{"token" => token} = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    {:ok, operator} = Lagrange.Operators.get_operator_by_email(email, authorize?: false)
    secret = :crypto.hash(:sha, "console fixture totp " <> email)

    {:ok, _operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: @password,
        totp_secret: secret,
        totp_code: code(secret, -1)
      })
      |> Ash.update()

    signed_in =
      Phoenix.ConnTest.dispatch(conn, LagrangeConsoleWeb.Endpoint, :post, "/sign-in", %{
        "operator" => %{"email" => email, "password" => @password, "totp_code" => code(secret, 0)}
      })

    302 = signed_in.status
    Phoenix.ConnTest.recycle(signed_in)
  end

  def user_conn(conn) do
    {user, _password} = Lagrange.Platform.TestSupport.Generators.Accounts.confirmed_user()
    {:ok, token, _claims} = AshAuthentication.Jwt.token_for_user(user)

    conn
    |> Phoenix.ConnTest.init_test_session(%{})
    |> Plug.Conn.put_session("user_token", token)
  end

  defp code(secret, offset),
    do: NimbleTOTP.verification_code(secret, time: System.os_time(:second) + offset * 30)
end
