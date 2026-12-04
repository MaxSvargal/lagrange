defmodule LagrangeWeb.Auth.Throttle do
  @moduledoc """
  Slows password guessing, reset-mail flooding and bulk registration: every
  attempt is counted per address and client, per address and per client, in
  fixed windows that lengthen as the count grows. Past a limit the attempt is
  refused, uncounted, with the time left until every exceeded window ends;
  nothing is held longer than an hour.

  A browser that has signed in to an address is remembered in a signed
  cookie, and the per-address limit does not apply to it, so strangers
  guessing at an address cannot lock its owner out. A successful sign-in
  clears the address's counts. A product's `sign_in` declaration may set the
  per-address sign-in limit with `address_limit` (`accounts/FR-082`).

  Both front-door forms ask it, and as a plug in front of the strategy routes
  it refuses the same requests posted directly. With `:recall` it copies the
  remembered addresses into the session, where a LiveView reads them.
  """
  @moduledoc tier: :public
  @behaviour Plug

  use Gettext, backend: LagrangeWeb.Gettext

  import Plug.Conn
  import Phoenix.Controller, only: [put_flash: 3]

  defmodule Counter do
    @moduledoc "The per-node attempt counter behind `LagrangeWeb.Auth.Throttle`."
    @moduledoc tier: :public
    use Hammer, backend: :ets
  end

  defmodule Source do
    @moduledoc "Who an attempt comes from: the client address and the addresses its browser has signed in to."
    @moduledoc tier: :public
    defstruct client: "unknown", known: []

    @type t :: %__MODULE__{client: String.t(), known: [String.t()]}
  end

  @minute 60_000
  @hour 60 * @minute

  @tiers %{
    sign_in: [
      {:pair, @minute, 5},
      {:pair, 15 * @minute, 10},
      {:pair, @hour, 20},
      {:address, @hour, 50},
      {:client, @hour, 200}
    ],
    reset: [
      {:pair, @minute, 1},
      {:pair, 15 * @minute, 3},
      {:address, @hour, 5},
      {:client, @hour, 50}
    ],
    register: [
      {:client, 15 * @minute, 10},
      {:client, @hour, 20}
    ],
    resend: [
      {:address, @minute, 1},
      {:address, @hour, 5},
      {:client, @hour, 20}
    ]
  }

  @old_cookie "_axonn_known"
  @session_key "known_addresses"
  @remembered 5
  @year 365 * 24 * 60 * 60

  @typedoc "Whether an attempt may go ahead, or how many seconds until it may."
  @type verdict :: :ok | {:limited, pos_integer()}

  @doc "Counts a sign-in to `address` from `source`, and whether it may be tried now."
  @spec sign_in(String.t() | nil, Source.t() | nil) :: verdict()
  def sign_in(address, source), do: attempt(:sign_in, address, source)

  @doc "Counts a reset request for `address` from `source`, and whether it may go ahead."
  @spec reset(String.t() | nil, Source.t() | nil) :: verdict()
  def reset(address, source), do: attempt(:reset, address, source)

  @doc "Counts a registration from `source`, and whether it may go ahead."
  @spec register(Source.t() | nil) :: verdict()
  def register(source), do: attempt(:register, nil, source)

  @doc "Counts a request for a new confirmation link to `address` from `source` (`accounts/FR-083`)."
  @spec resend(String.t() | nil, Source.t() | nil) :: verdict()
  def resend(address, source), do: attempt(:resend, address, source)

  @doc "Clears the sign-in counts of `address` once its password was proven."
  @spec proven(String.t() | nil, Source.t() | nil) :: :ok
  def proven(address, source) do
    source = source || %Source{}

    for {tier, scale, _limit} <- tiers(:sign_in), tier != :client do
      Counter.set(key(:sign_in, tier, address, source.client, scale), scale, 0)
    end

    :ok
  end

  @doc """
  After a sign-in, reset or confirmation that admitted `address`: clears its
  counts and remembers this browser as one that signs in to it.
  """
  @spec admitted(Plug.Conn.t(), String.t() | nil) :: Plug.Conn.t()
  def admitted(conn, address) when is_binary(address) do
    conn = fetch_cookies(conn, signed: [cookie(), @old_cookie])
    proven(address, source(conn))

    known =
      [digest(address) | List.delete(known(conn), digest(address))] |> Enum.take(@remembered)

    conn
    |> put_resp_cookie(cookie(), known,
      sign: true,
      max_age: @year,
      same_site: "Lax",
      http_only: true
    )
    |> put_session(@session_key, known)
  end

  def admitted(conn, _address), do: conn

  @doc "Where a request's attempt comes from."
  @spec source(Plug.Conn.t()) :: Source.t()
  def source(%Plug.Conn{} = conn) do
    conn = fetch_cookies(conn, signed: [cookie(), @old_cookie])
    %Source{client: client(conn.remote_ip, conn.req_headers), known: known(conn)}
  end

  @doc "Where a LiveView's attempt comes from: its peer data, `x_headers` and session."
  @spec source(map() | nil, [{String.t(), String.t()}] | nil, map()) :: Source.t()
  def source(peer, x_headers, session) do
    %Source{
      client: client(peer && peer[:address], x_headers || []),
      known: valid_known(session[@session_key])
    }
  end

  @doc "The sentence telling a person how long to wait."
  @spec message(pos_integer()) :: String.t()
  def message(seconds) when seconds < 60 do
    ngettext(
      "Too many attempts. Try again in %{count} second.",
      "Too many attempts. Try again in %{count} seconds.",
      seconds
    )
  end

  def message(seconds) do
    ngettext(
      "Too many attempts. Try again in %{count} minute.",
      "Too many attempts. Try again in %{count} minutes.",
      div(seconds + 59, 60)
    )
  end

  # ⚠️ The front proxy shares the host, so only a loopback peer is believed: the
  # last `x-forwarded-for` hop is the one it appended.
  defp client(ip, headers) when is_tuple(ip) do
    with true <- loopback?(ip),
         {_name, value} <- List.keyfind(headers, "x-forwarded-for", 0),
         hop = value |> String.split(",") |> List.last() |> String.trim(),
         {:ok, forwarded} <- :inet.parse_strict_address(String.to_charlist(hop)) do
      format(forwarded)
    else
      _direct -> format(ip)
    end
  end

  defp client(_ip, _headers), do: "unknown"

  defp loopback?({127, _, _, _}), do: true
  defp loopback?({0, 0, 0, 0, 0, 0, 0, 1}), do: true
  defp loopback?({0, 0, 0, 0, 0, 0xFFFF, high, _low}), do: Bitwise.bsr(high, 8) == 127
  defp loopback?(_remote), do: false

  defp format(ip), do: ip |> :inet.ntoa() |> to_string()

  defp known(conn), do: valid_known(conn.cookies[cookie()] || conn.cookies[@old_cookie])

  defp cookie, do: "_#{Lagrange.Config.product_slug()}_known"

  defp valid_known(list) when is_list(list), do: Enum.filter(list, &is_binary/1)
  defp valid_known(_none), do: []

  defp digest(address),
    do:
      :crypto.hash(:sha256, normalize(address))
      |> binary_part(0, 16)
      |> Base.url_encode64(padding: false)

  defp attempt(action, address, source) do
    source = source || %Source{}
    tiers = Enum.reject(tiers(action), &skipped?(&1, address, source))

    case waits(tiers, action, address, source, &over/3) do
      [] -> tiers |> waits(action, address, source, &hit/3) |> verdict()
      waits -> verdict(waits)
    end
  end

  # A product's declared per-address sign-in limit replaces the platform's
  # (`accounts/FR-082`); the declaration bounds it to the hour.
  defp tiers(:sign_in) do
    case Lagrange.Config.product_fact([:sign_in], :address_limit) do
      [_ | _] = limit ->
        Enum.map(@tiers.sign_in, fn
          {:address, _scale, _limit} -> {:address, limit[:minutes] * @minute, limit[:attempts]}
          tier -> tier
        end)

      _none ->
        @tiers.sign_in
    end
  end

  defp tiers(action), do: @tiers[action]

  defp skipped?({:address, _scale, _limit}, address, source),
    do: is_binary(address) and digest(address) in source.known

  defp skipped?(_tier, _address, _source), do: false

  defp waits(tiers, action, address, source, measure) do
    for {tier, scale, limit} <- tiers,
        wait = measure.(key(action, tier, address, source.client, scale), scale, limit),
        do: wait
  end

  defp over(key, scale, limit) do
    if Counter.get(key, scale) >= limit,
      do: scale - rem(System.system_time(:millisecond), scale)
  end

  defp hit(key, scale, limit) do
    case Counter.hit(key, scale, limit) do
      {:allow, _count} -> nil
      {:deny, ms} -> ms
    end
  end

  defp verdict([]), do: :ok
  defp verdict(waits), do: {:limited, max(div(Enum.max(waits) + 999, 1_000), 1)}

  defp key(action, :pair, address, client, scale),
    do: {action, :pair, normalize(address), client, scale}

  defp key(action, :address, address, _client, scale),
    do: {action, :address, normalize(address), scale}

  defp key(action, :client, _address, client, scale), do: {action, :client, client, scale}

  defp normalize(address) when is_binary(address),
    do: address |> String.trim() |> String.downcase()

  defp normalize(_address), do: ""

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, :recall) do
    conn = fetch_cookies(conn, signed: [cookie(), @old_cookie])

    case {known(conn), get_session(conn, @session_key)} do
      {[], _held} -> conn
      {known, known} -> conn
      {known, _held} -> put_session(conn, @session_key, known)
    end
  end

  def call(%Plug.Conn{method: "POST"} = conn, _opts) do
    case route(conn.path_info) do
      nil -> conn
      form -> guard(conn, form)
    end
  end

  def call(conn, _opts), do: conn

  defp route(["auth", "user", "password", "sign_in"]), do: :sign_in
  defp route(["auth", "user", "password", "register"]), do: :register
  defp route(["auth", "user", "password", "reset_request"]), do: :reset
  defp route(["reset"]), do: :reset
  defp route(_path), do: nil

  defp guard(conn, form) do
    address = get_in(conn.body_params, ["user", "email"])

    case attempt(form, address, source(conn)) do
      :ok ->
        conn

      {:limited, seconds} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(seconds))
        |> then(&if(is_binary(address), do: put_flash(&1, :identity_email, address), else: &1))
        |> LagrangeWeb.Auth.Door.refuse(form_param(form), message(seconds))
        |> halt()
    end
  end

  defp form_param(:sign_in), do: "sign-in"
  defp form_param(form), do: Atom.to_string(form)
end
