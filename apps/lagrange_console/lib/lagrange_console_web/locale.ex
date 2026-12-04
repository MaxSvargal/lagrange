defmodule LagrangeConsoleWeb.Locale do
  @moduledoc """
  The page's language (`monitoring-console/FR-028`): a valid `?locale=`, else
  the session's, else the `console_locale` cookie's, else English. A valid
  `?locale=` is kept in the session and the cookie. As an `on_mount` hook it
  puts the session's language into the LiveView process and keeps the page's
  address for the switch.
  """
  import Plug.Conn

  @locales ~w(en ru)
  @default "en"
  @key "locale"
  @cookie "console_locale"
  @cookie_options [
    max_age: 365 * 86_400,
    http_only: true,
    secure: true,
    same_site: "Lax"
  ]

  @doc "The languages the console offers."
  @spec locales() :: [String.t()]
  def locales, do: @locales

  @doc "`value` when it names an offered language, else `nil`."
  @spec valid(term()) :: String.t() | nil
  def valid(value) when value in @locales, do: value
  def valid(_value), do: nil

  @doc "The language of `conn`'s cookie, else English; for pages rendered before the browser pipeline."
  @spec from_cookie(Plug.Conn.t()) :: String.t()
  def from_cookie(conn), do: valid(fetch_cookies(conn).cookies[@cookie]) || @default

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = conn |> fetch_cookies() |> fetch_query_params()

    case valid(conn.query_params[@key]) do
      nil ->
        kept = valid(get_session(conn, @key))
        locale = kept || valid(conn.cookies[@cookie]) || @default
        conn = if kept == locale, do: conn, else: put_session(conn, @key, locale)
        use_locale(conn, locale)

      chosen ->
        conn
        |> put_session(@key, chosen)
        |> put_resp_cookie(@cookie, chosen, @cookie_options)
        |> use_locale(chosen)
    end
  end

  defp use_locale(conn, locale) do
    Gettext.put_locale(LagrangeConsoleWeb.Gettext, locale)
    assign(conn, :locale, locale)
  end

  def on_mount(:default, _params, session, socket) do
    locale = valid(session[@key]) || @default
    Gettext.put_locale(LagrangeConsoleWeb.Gettext, locale)

    {:cont,
     socket
     |> Phoenix.Component.assign(locale: locale, locale_address: "/")
     |> Phoenix.LiveView.attach_hook(:locale_address, :handle_params, &address/3)}
  end

  defp address(_params, uri, socket) do
    %URI{path: path, query: query} = URI.parse(uri)
    {:cont, Phoenix.Component.assign(socket, :locale_address, %URI{path: path, query: query})}
  end

  @doc "`address` with its `locale` query value set to `locale` and every other value kept."
  @spec switch(URI.t() | String.t(), String.t()) :: String.t()
  def switch(address, locale) do
    %URI{path: path, query: query} = URI.parse(to_string(address))
    params = (query || "") |> URI.decode_query() |> Map.put(@key, locale)
    path <> "?" <> URI.encode_query(params)
  end
end
