defmodule LagrangeWeb.Plugs.Locale do
  @moduledoc """
  Decides the language a request is rendered in, and puts it in Gettext's
  process locale, `conn.assigns.locale` and the session under `"locale"`.

  A signed-in person's stored `locale` always wins over `Accept-Language`. The
  header is read only for a signed-out visitor, and nothing is written to any
  account; the one place it reaches an account is the first confirmed sign-in,
  in `LagrangeWeb.AuthController`, through `header_locale/1`.

  A visitor's `?locale=<code>` for a language in the set is kept in the
  session under `"locale_choice"` and outranks the header (`web-shell/FR-438`).

  The session carries it because a LiveView's connected mount has no request
  headers; `LagrangeWeb.Live.LocaleHook` reads it back for a visitor.

  The header is matched only against `Lagrange.Accounts.Locale.values/0`, never
  through `String.to_atom/1`. Anything else, malformed or `q=0` resolves to
  `Lagrange.Accounts.Locale.default/0` rather than raising.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"
  @behaviour Plug

  import Plug.Conn

  alias Lagrange.Accounts.Locale

  @session_key "locale"
  @choice_key "locale_choice"

  # Primary subtag -> value, e.g. "ru" -> :ru, built from the enum.
  @by_tag Map.new(Locale.values(), &{Atom.to_string(&1), &1})

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = choose(conn)
    locale = resolve(conn)
    Gettext.put_locale(Atom.to_string(locale))
    Locale.put_current(locale)

    conn
    |> assign(:locale, locale)
    |> remember(locale)
  end

  @doc "The session key a LiveView reads the resolved locale back from."
  @spec session_key() :: String.t()
  def session_key, do: @session_key

  @doc """
  The language the request's `Accept-Language` header asks for, resolved into
  the closed set. The first confirmed sign-in uses it to set a person's stored
  language.
  """
  @spec header_locale(Plug.Conn.t()) :: Locale.t()
  def header_locale(conn) do
    conn |> get_req_header("accept-language") |> Enum.join(",") |> parse()
  end

  @doc "A visitor's language: the one they chose this session, else the header's."
  @spec visitor_locale(Plug.Conn.t()) :: Locale.t()
  def visitor_locale(conn) do
    Map.get(@by_tag, get_session(conn, @choice_key) || "") || header_locale(conn)
  end

  @doc """
  Resolves an `Accept-Language` value to a member of
  `Lagrange.Accounts.Locale.values/0`. Total: every binary, including `nil`,
  resolves.

  Entries are ranked by `q` (default 1), ties keep header order, and each is
  matched on its primary subtag, so `ru-RU` is Russian. A `q` that does not
  parse is treated as 0, the same as an entry the sender refused.
  """
  @spec parse(String.t() | nil) :: Locale.t()
  def parse(header) when is_binary(header) do
    header
    |> String.split(",")
    |> Enum.with_index()
    |> Enum.flat_map(&entry/1)
    |> Enum.sort_by(fn {q, index, _locale} -> {-q, index} end)
    |> case do
      [{_q, _index, locale} | _] -> locale
      [] -> Locale.default()
    end
  end

  def parse(_header), do: Locale.default()

  defp resolve(conn) do
    case conn.assigns[:current_user] do
      %{locale: locale} when is_atom(locale) and not is_nil(locale) -> locale
      _ -> visitor_locale(conn)
    end
  end

  defp choose(conn) do
    conn = fetch_query_params(conn)

    case conn.query_params do
      %{"locale" => code} when is_map_key(@by_tag, code) -> put_session(conn, @choice_key, code)
      _ -> conn
    end
  end

  # Rewritten only on change, to avoid a `set-cookie` on every response.
  defp remember(conn, locale) do
    value = Atom.to_string(locale)

    case get_session(conn, @session_key) do
      ^value -> conn
      _ -> put_session(conn, @session_key, value)
    end
  end

  defp entry({raw, index}) do
    [tag | params] = raw |> String.split(";") |> Enum.map(&String.trim/1)
    primary = tag |> String.split("-", parts: 2) |> hd() |> String.downcase(:ascii)

    with {:ok, locale} <- Map.fetch(@by_tag, primary),
         q when q > 0 <- quality(params) do
      [{q, index, locale}]
    else
      _ -> []
    end
  end

  defp quality(params) do
    Enum.find_value(params, 1.0, fn param ->
      case String.split(param, "=", parts: 2) do
        [key, value] -> if String.downcase(String.trim(key), :ascii) == "q", do: q_value(value)
        _ -> nil
      end
    end)
  end

  defp q_value(value) do
    case Float.parse(String.trim(value)) do
      {q, ""} when q >= 0 and q <= 1 -> q
      _ -> 0.0
    end
  end
end
