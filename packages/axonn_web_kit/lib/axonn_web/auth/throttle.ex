defmodule AxonnWeb.Auth.Throttle do
  @moduledoc """
  Slows password guessing and reset-mail flooding: failed sign-ins and reset
  requests are counted per address and client, per address and per client, in
  fixed windows that lengthen as the count grows. Past a limit the attempt is
  refused with the time left until it may be tried again; nothing is held
  longer than an hour.

  Both front-door forms ask it, and as a plug in front of the strategy routes
  it refuses the same requests posted directly.
  """
  @behaviour Plug

  use Gettext, backend: AxonnWeb.Gettext

  import Plug.Conn
  import Phoenix.Controller, only: [put_flash: 3, redirect: 2]

  defmodule Counter do
    @moduledoc "The per-node attempt counter behind `AxonnWeb.Auth.Throttle`."
    use Hammer, backend: :ets
  end

  @minute 60_000
  @hour 60 * @minute

  @sign_in [
    {:pair, @minute, 5},
    {:pair, 15 * @minute, 10},
    {:pair, @hour, 20},
    {:address, @hour, 50},
    {:client, @hour, 200}
  ]

  @reset [
    {:pair, @minute, 1},
    {:pair, 15 * @minute, 3},
    {:address, @hour, 5},
    {:client, @hour, 50}
  ]

  @typedoc "Whether an attempt may go ahead, or how many seconds until it may."
  @type verdict :: :ok | {:limited, pos_integer()}

  @doc "Whether a sign-in to `address` from `client` may be tried now."
  @spec check_sign_in(String.t() | nil, String.t()) :: verdict()
  def check_sign_in(address, client), do: check(:sign_in, @sign_in, address, client)

  @doc "Counts a sign-in to `address` from `client` that was refused."
  @spec sign_in_failed(String.t() | nil, String.t()) :: :ok
  def sign_in_failed(address, client) do
    Enum.each(@sign_in, fn {tier, scale, _limit} ->
      Counter.inc(key(:sign_in, tier, address, client, scale), scale)
    end)
  end

  @doc "Counts a reset request for `address` from `client`, and whether it may go ahead."
  @spec reset(String.t() | nil, String.t()) :: verdict()
  def reset(address, client) do
    with :ok <- check(:reset, @reset, address, client) do
      Enum.each(@reset, fn {tier, scale, _limit} ->
        Counter.inc(key(:reset, tier, address, client, scale), scale)
      end)
    end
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

  @doc "The client address a request or a socket's peer data names."
  @spec client(Plug.Conn.t() | map() | nil) :: String.t()
  def client(%Plug.Conn{remote_ip: ip}), do: format(ip)
  def client(%{address: ip}), do: format(ip)
  def client(_unknown), do: "unknown"

  defp format(ip) when is_tuple(ip), do: ip |> :inet.ntoa() |> to_string()
  defp format(_ip), do: "unknown"

  defp check(action, tiers, address, client) do
    Enum.reduce_while(tiers, :ok, fn {tier, scale, limit}, :ok ->
      case Counter.get(key(action, tier, address, client, scale), scale) do
        count when count >= limit -> {:halt, {:limited, retry(scale)}}
        _count -> {:cont, :ok}
      end
    end)
  end

  defp retry(scale), do: max(div(scale - rem(System.system_time(:millisecond), scale), 1_000), 1)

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
  def call(%Plug.Conn{method: "POST"} = conn, _opts) do
    case route(conn.path_info) do
      nil -> conn
      form -> guard(conn, form)
    end
  end

  def call(conn, _opts), do: conn

  defp route(["auth", "user", "password", "sign_in"]), do: :sign_in
  defp route(["auth", "user", "password", "reset_request"]), do: :reset
  defp route(["reset"]), do: :reset
  defp route(_path), do: nil

  defp guard(conn, form) do
    address = get_in(conn.body_params, ["user", "email"])
    client = client(conn)

    verdict =
      case form do
        :sign_in -> check_sign_in(address, client)
        :reset -> reset(address, client)
      end

    case verdict do
      :ok ->
        conn

      {:limited, seconds} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(seconds))
        |> put_flash(:identity_error, message(seconds))
        |> then(&if(is_binary(address), do: put_flash(&1, :identity_email, address), else: &1))
        |> redirect(to: "/?identity=#{if form == :sign_in, do: "sign-in", else: "reset"}")
        |> halt()
    end
  end
end
