defmodule VisitorSignIn.Session do
  @moduledoc """
  A visitor's session (`accounts/FR-102`): a plug that reads a cookie bound
  to one host, `HttpOnly`, `Secure`, `SameSite=Lax`, signed with a key
  derived from that host's secret, `HKDF(host secret, "visitor-session")`.
  The cookie holds a session id kept in the store, sliding 60 days from the
  last visit, so `end_all/2` signs a visitor out on every device on their
  next request. The plug assigns `:visitor_account`, `nil` when signed out.

      plug VisitorSignIn.Session,
        store: {VisitorSignIn.Store.Ecto, MyApp.Repo},
        secret: &MyApp.Hosts.secret/1

  `secret` is given the request's host. `store` may be a function giving it.
  """
  @behaviour Plug

  import Plug.Conn

  alias VisitorSignIn.Store

  @cookie "_visitor_session"
  @ttl 60 * 24 * 60 * 60

  @impl true
  def init(opts) do
    %{
      store: Keyword.fetch!(opts, :store),
      secret: Keyword.fetch!(opts, :secret),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:second) end)
    }
  end

  @impl true
  def call(conn, opts) do
    conn = fetch_cookies(conn)
    now = opts.clock.()

    with token when is_binary(token) <- conn.cookies[@cookie],
         {:ok, id} <- Plug.Crypto.MessageVerifier.verify(token, key(conn, opts)),
         {:ok, account} <- Store.peek(store(opts), :session, Store.digest(id), now) do
      Store.touch(store(opts), :session, Store.digest(id), now + @ttl)

      conn
      |> put_cookie(token)
      |> assign(:visitor_account, account)
      |> put_private(:visitor_sign_in, %{opts: opts, id: id})
    else
      _signed_out ->
        conn
        |> then(&if(&1.cookies[@cookie], do: delete_resp_cookie(&1, @cookie), else: &1))
        |> assign(:visitor_account, nil)
        |> put_private(:visitor_sign_in, %{opts: opts, id: nil})
    end
  end

  @doc "Signs `account` in on this host with a new session; `account` is a string id."
  @spec sign_in(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def sign_in(%Plug.Conn{private: %{visitor_sign_in: %{opts: opts}}} = conn, account)
      when is_binary(account) do
    id = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    Store.put(store(opts), :session, Store.digest(id), account, account, opts.clock.() + @ttl)

    conn
    |> put_cookie(Plug.Crypto.MessageVerifier.sign(id, key(conn, opts)))
    |> assign(:visitor_account, account)
    |> put_private(:visitor_sign_in, %{opts: opts, id: id})
  end

  @doc "Ends this session."
  @spec sign_out(Plug.Conn.t()) :: Plug.Conn.t()
  def sign_out(%Plug.Conn{private: %{visitor_sign_in: %{opts: opts, id: id}}} = conn) do
    if id, do: Store.spend(store(opts), :session, Store.digest(id), opts.clock.())
    conn |> delete_resp_cookie(@cookie) |> assign(:visitor_account, nil)
  end

  @doc "Ends every session of `account` in `store`."
  @spec end_all(Store.t(), String.t()) :: :ok
  def end_all(store, account), do: Store.drop_subject(store, :session, account)

  @doc "The key of the session cookie on a host with `secret`."
  @spec key(binary()) :: binary()
  def key(secret), do: hkdf(secret, "visitor-session", 32)

  defp key(conn, opts), do: key(opts.secret.(conn.host))

  defp store(%{store: fun}) when is_function(fun, 0), do: fun.()
  defp store(%{store: store}), do: store

  defp put_cookie(conn, token),
    do:
      put_resp_cookie(conn, @cookie, token,
        http_only: true,
        secure: true,
        same_site: "Lax",
        max_age: @ttl
      )

  # RFC 5869 with SHA-256 and no salt.
  defp hkdf(secret, info, length) do
    prk = :crypto.mac(:hmac, :sha256, <<0::256>>, secret)

    Stream.unfold({<<>>, 1}, fn {previous, i} ->
      block = :crypto.mac(:hmac, :sha256, prk, previous <> info <> <<i>>)
      {block, {block, i + 1}}
    end)
    |> Enum.take(div(length + 31, 32))
    |> IO.iodata_to_binary()
    |> binary_part(0, length)
  end
end
