defmodule Lagrange.Passkeys.Strategy.Plug do
  @moduledoc """
  The `passkey` strategy's two phases: `options` answers
  request options and binds the challenge to the browser in its own signed
  cookie, beside the last few so each open tab keeps its own; `sign_in` runs
  the sign-in read and leaves the result to the app's `AuthController`.

  The binding stays out of the session: an options request answered while
  another request writes the session would put back the session it was sent
  with, and lose what the other one held.
  """
  @moduledoc tier: :internal

  import Ash.PlugHelpers, only: [get_actor: 1, get_tenant: 1, get_context: 1]
  import AshAuthentication.Plug.Helpers, only: [store_authentication_result: 2]

  alias AshAuthentication.Errors.AuthenticationFailed
  alias Lagrange.Passkeys.Strategy

  @old_cookie "_axonn_passkey"
  @cookie_max_age 15 * 60
  @bound_per_browser 8

  @doc false
  def options(conn, strategy) do
    with {:ok, rp} <- Lagrange.Passkeys.relying_party(strategy.relying_party),
         {:ok, challenge} <-
           Lagrange.Passkeys.Challenges.issue(strategy.challenge_resource, :sign_in) do
      public_key =
        Lagrange.Passkeys.options(:sign_in,
          relying_party: rp,
          challenge: challenge.challenge,
          user_verification: Strategy.user_verification(strategy)
        )

      conn
      |> bind([challenge.id | bound(conn)] |> Enum.take(@bound_per_browser))
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(
        200,
        Jason.encode!(%{"challengeId" => challenge.id, "publicKey" => public_key})
      )
    else
      {:error, :unconfigured} -> Plug.Conn.send_resp(conn, 404, "")
      {:error, _reason} -> Plug.Conn.send_resp(conn, 503, "")
    end
  end

  @doc false
  def sign_in(conn, strategy) do
    bound = bound(conn)
    posted = conn.params["challengeId"]

    conn =
      case List.delete(bound, posted) do
        [] -> Plug.Conn.delete_resp_cookie(conn, cookie(), cookie_opts(conn))
        rest -> bind(conn, rest)
      end
      |> forget_old_cookie()

    params = %{"challenge_id" => posted, "response" => conn.params["credential"]}

    context = Map.put(get_context(conn) || %{}, :passkey_session_challenge, bound)

    opts =
      [actor: get_actor(conn), tenant: get_tenant(conn), context: context]
      |> Enum.reject(&is_nil(elem(&1, 1)))

    store_authentication_result(conn, run_sign_in(strategy, params, opts))
  end

  defp bind(conn, ids),
    do: Plug.Conn.put_resp_cookie(conn, cookie(), ids, [sign: true] ++ cookie_opts(conn))

  # A product whose slug makes the old name has one cookie, just written.
  defp forget_old_cookie(conn) do
    if cookie() == @old_cookie,
      do: conn,
      else: Plug.Conn.delete_resp_cookie(conn, @old_cookie, cookie_opts(conn))
  end

  defp cookie, do: "_#{Lagrange.Config.product_slug()}_passkey"

  defp cookie_opts(conn),
    do: [
      max_age: @cookie_max_age,
      http_only: true,
      same_site: "Lax",
      secure: conn.scheme == :https
    ]

  defp bound(conn) do
    cookies = Plug.Conn.fetch_cookies(conn, signed: [cookie(), @old_cookie]).cookies

    case cookies[cookie()] || cookies[@old_cookie] do
      ids when is_list(ids) -> Enum.filter(ids, &is_binary/1)
      _none -> []
    end
  end

  @doc false
  def run_sign_in(strategy, params, options) do
    {context, options} = Keyword.pop(options, :context, %{})

    context =
      context
      |> Map.new()
      |> Map.merge(%{strategy_name: strategy.name, private: %{ash_authentication?: true}})

    options =
      Keyword.put_new_lazy(options, :domain, fn ->
        AshAuthentication.Info.domain!(strategy.resource)
      end)

    strategy.resource
    |> Ash.Query.new()
    |> Ash.Query.set_context(context)
    |> Ash.Query.for_read(strategy.sign_in_action_name, params, options)
    |> Ash.read()
    |> case do
      {:ok, [user]} -> {:ok, user}
      {:ok, _none_or_many} -> {:error, failed(strategy, "no single account")}
      {:error, %AuthenticationFailed{} = error} -> {:error, error}
      {:error, error} -> {:error, failed(strategy, error)}
    end
  end

  defp failed(strategy, caused_by) do
    AuthenticationFailed.exception(strategy: strategy, caused_by: caused_by)
  end
end
