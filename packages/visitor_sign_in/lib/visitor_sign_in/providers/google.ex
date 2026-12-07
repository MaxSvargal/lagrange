if Code.ensure_loaded?(Assent.Strategy.Google) do
  defmodule VisitorSignIn.Providers.Google do
    @moduledoc """
    Sign-in with Google (`accounts/FR-099`), OpenID Connect's code flow over
    `assent`, with PKCE, a state and a nonce. `start/2` keeps them for 10
    minutes, bound to the context's `:browser`; `finish/2` takes Google's
    answer only from that browser, once, and only with an `id_token` signed
    by Google's keys for this client, with its issuer, expiry and nonce. A
    refusal is logged without any token.

    The context carries `settings.client_id`, `secrets.client_secret`,
    `:return_to`, the callback URL, and optionally `:assent`, further
    `assent` configuration such as an HTTP adapter.
    """
    @behaviour VisitorSignIn.Provider

    require Logger

    alias Assent.Strategy.Google, as: Strategy
    alias VisitorSignIn.Store

    @ttl 10 * 60

    @impl true
    def start(_params, ctx) do
      nonce = Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

      case ctx |> config() |> Keyword.put(:nonce, nonce) |> Strategy.authorize_url() do
        {:ok, %{url: url, session_params: %{state: state} = session_params}} ->
          Store.put(
            ctx.store,
            :google_state,
            Store.digest(state),
            %{browser: ctx.browser, session_params: session_params},
            nil,
            VisitorSignIn.now(ctx) + @ttl
          )

          {:redirect, url}

        {:error, error} ->
          refused(error)
      end
    end

    @impl true
    def finish(%{"state" => state, "code" => code} = params, ctx)
        when is_binary(state) and is_binary(code) do
      key = Store.digest(state)
      now = VisitorSignIn.now(ctx)

      with {:ok, %{browser: browser}} <- Store.peek(ctx.store, :google_state, key, now),
           true <- Plug.Crypto.secure_compare(browser, ctx.browser) || {:error, :invalid},
           {:ok, %{session_params: session_params}} <-
             Store.spend(ctx.store, :google_state, key, now) do
        ctx
        |> config()
        |> Keyword.put(:session_params, session_params)
        |> Strategy.callback(Map.take(params, ["state", "code"]))
        |> identity()
      end
    end

    def finish(_params, _ctx), do: {:error, :invalid}

    defp identity({:ok, %{user: user}}) do
      {:ok,
       %{
         provider: :google,
         subject: user["sub"],
         email: user["email"],
         email_verified?: user["email_verified"] == true,
         name: user["name"]
       }}
    end

    defp identity({:error, error}), do: refused(error)

    defp refused(error) do
      message = if is_exception(error), do: Exception.message(error), else: inspect(error)
      Logger.warning("Google sign-in refused: " <> redact(message))
      {:error, :invalid}
    end

    defp redact(text), do: String.replace(text, ~r/[\w-]{8,}\.[\w-]{8,}\.[\w-]+/, "[token]")

    defp config(ctx) do
      Keyword.merge(
        [
          client_id: ctx.settings.client_id,
          client_secret: ctx.secrets.client_secret,
          redirect_uri: ctx.return_to,
          code_verifier: true
        ],
        Map.get(ctx, :assent, [])
      )
    end
  end
end
