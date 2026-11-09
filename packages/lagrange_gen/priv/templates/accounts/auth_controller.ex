defmodule MyAppWeb.AuthController do
  use MyAppWeb, :controller

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias MyApp.Accounts.{Claim, Limiter, Teams, User}

  @mismatch "That email and password do not match."
  @failed "This could not be saved. Please try again."

  def new_account(conn, _params), do: render(conn, :sign_up, email: "", errors: [])

  def new_session(conn, _params), do: render(conn, :sign_in, email: "", errors: [])

  def sign_up(conn, params) do
    {email, password} = credentials(params)
    keys = keys(conn, email)

    with :ok <- Limiter.hit(keys),
         {:ok, user} <-
           Strategy.action(strategy(), :register, %{"email" => email, "password" => password}) do
      Limiter.refund(keys)
      signed_in(conn, user, true)
    else
      {:wait, seconds} ->
        render(conn, :sign_up, email: email, errors: [Limiter.message(seconds)])

      {:error, error} ->
        render(conn, :sign_up, email: email, errors: sentences(error))
    end
  end

  def sign_in(conn, params) do
    {email, password} = credentials(params)
    keys = keys(conn, email)

    with :ok <- Limiter.hit(keys),
         {:ok, user} <-
           Strategy.action(strategy(), :sign_in, %{"email" => email, "password" => password}) do
      Limiter.refund(keys)
      Limiter.forget({:email, normal(email)})
      signed_in(conn, user, false)
    else
      {:wait, seconds} ->
        render(conn, :sign_in, email: email, errors: [Limiter.message(seconds)])

      {:error, _error} ->
        render(conn, :sign_in, email: email, errors: [@mismatch])
    end
  end

  def sign_out(%{method: "POST"} = conn, _params) do
    if user = conn.assigns.who.user, do: disconnect(user)

    conn
    |> Helpers.revoke_session_tokens(:my_app)
    |> configure_session(drop: true)
    |> redirect(to: "/")
  end

  def sign_out(conn, _params) do
    if conn.assigns.who.user,
      do: render(conn, :sign_out),
      else: redirect(conn, to: "/")
  end

  @doc "Closes every open page `user` has, so each reconnects as who its session now says."
  def disconnect(user), do: MyAppWeb.Endpoint.broadcast(live_socket_id(user), "disconnect", %{})

  defp live_socket_id(user), do: "users_sessions:#{user.id}"

  defp signed_in(conn, user, new?) do
    :ok = Claim.claim(get_session(conn, :visitor_id), user)
    organization = Teams.arrive(user, get_session(conn, :invitation), new?)

    conn
    |> Helpers.store_in_session(user)
    |> put_session(:live_socket_id, live_socket_id(user))
    |> delete_session(:invitation)
    |> put_session(:organization_id, organization)
    |> MyAppWeb.Members.back()
  end

  defp strategy, do: Info.strategy!(User, :password)

  defp credentials(params),
    do: {String.trim(to_string(params["email"])), to_string(params["password"])}

  defp keys(conn, email),
    do: [
      {:email, normal(email)},
      {:address, conn |> MyAppWeb.ClientAddress.client() |> :inet.ntoa() |> to_string()}
    ]

  defp normal(email), do: String.downcase(email)

  defp sentences(%{errors: [_ | _] = errors}), do: errors |> Enum.map(&sentence/1) |> Enum.uniq()
  defp sentences(_error), do: [@failed]

  defp sentence(%{field: :email, message: message}) when is_binary(message) do
    if message =~ "taken",
      do: "An account with that email already exists. Sign in instead.",
      else: "Enter a valid email address."
  end

  defp sentence(%{field: :password}), do: "Choose a password of at least 8 characters."
  defp sentence(_error), do: @failed
end
