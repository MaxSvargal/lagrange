defmodule Lagrange.Hosting.Routing.Pacing do
  @moduledoc """
  Bounds the rate of first-time certificate issuance.

  Platform code, not proxy config: Caddy has no `on_demand_tls` interval or
  burst options, so the `ask` endpoint is the only place a burst of
  first-time issuance can be bounded. It is counter arithmetic against an ETS
  table.

  Only first-time issuance is paced. A hostname that already holds a
  certificate bypasses this entirely, or a flood of unseen hostnames could
  refuse a live tenant's renewal. `seen` below is what distinguishes the two.

  A hostname is seen once its issuance is confirmed, never at admission
  (`routing/FR-056`): admission asks this process to confirm, which completes
  one TLS handshake against the local proxy with the hostname as SNI and marks
  it seen if the proxy presents a certificate for it. The handshake waits on
  the issuance already in flight. A failed issuance stays unseen, so its
  retries stay paced. One confirmation per hostname runs at a time, so the
  probe's own handshake cannot start another.

  The window is per-instance and in memory, deliberately: this bounds cost
  against an external authority, not an authorization boundary (who may obtain
  a certificate is enforced separately, in the database). A confirmation is
  also kept as an `Lagrange.Hosting.Routing.IssuedHostname` (`routing/FR-057`) and loaded
  into memory at start, and broadcast to every instance's pacing, so a restart,
  a deploy or another node still lets a renewal through while the handshake
  path reads no database. A paced refusal is a plain `403` with an empty body, like every other
  refusal, so it is no enumeration oracle.

  Admission is one atomic increment: `:ets.update_counter/4` against one
  counter per window, decided from the caller's own returned position so
  concurrent callers cannot both be the *n*-th.

  The window is a fixed bucket, keyed by its ordinal, and swept: a sweep
  removes closed windows' counters, or the table grows one row per window
  forever. A `{:seen, hostname}` entry holds the window its hostname was last
  checked in, and the sweep removes one untouched for longer than a
  certificate lives (`routing/FR-059`, 100 days by default): a live tenant's
  renewal checks it well inside that, and the recorded `IssuedHostname`
  restores it at the next start. `{:confirming, hostname}` entries are left
  to the probe that removes them.
  """
  @moduledoc tier: :public
  use GenServer

  require Logger

  alias Lagrange.Hosting.Routing.IssuedHostname

  @table __MODULE__.Table
  @default_window_ms :timer.minutes(2)
  @default_burst 5
  @default_seen_ms :timer.hours(24 * 100)
  @confirm_delay_ms 1_000
  @confirm_timeout_ms :timer.minutes(2)
  @proxy_tls {~c"127.0.0.1", 443}
  @topic "routing:issued"

  @doc false
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc """
  Whether `hostname` may be issued for now.

  Returns `:ok` or `{:error, :paced}`. A hostname seen before is always `:ok` —
  see the moduledoc.
  """
  @spec check(String.t()) :: :ok | {:error, :paced}
  def check(hostname) when is_binary(hostname) do
    if ready?() do
      do_check(hostname, window_ms(), burst())
    else
      # Not started (most unit tests, and any caller that has not put this in a
      # supervision tree). Pacing is a cost control, not a security boundary, so
      # its absence must not refuse traffic -- unlike `authorize_hostname/1`,
      # where the fail-closed direction is the opposite one.
      :ok
    end
  end

  @doc "Marks `hostname` as holding a certificate, so it bypasses pacing from now on."
  @spec issued(String.t()) :: :ok
  def issued(hostname) when is_binary(hostname) do
    if ready?(), do: :ets.insert(@table, {{:seen, hostname}, window(window_ms())})
    :ok
  end

  @doc """
  Marks `hostname` issued if the local proxy presents a certificate for it.
  Returns whether it did.
  """
  @spec confirm(String.t()) :: boolean()
  def confirm(hostname) when is_binary(hostname) do
    presents? = presents_certificate?(hostname)

    if presents? do
      record_issued(hostname)
      issued(hostname)
      Phoenix.PubSub.broadcast(Lagrange.Platform.Config.pubsub(), @topic, {:issued, hostname})
    end

    presents?
  end

  @doc "Forgets all state. Test support."
  @spec reset() :: :ok
  def reset do
    if ready?(), do: :ets.delete_all_objects(@table)
    :ok
  end

  defp do_check(hostname, window_ms, burst) do
    # Already issued: bypass entirely. This clause is the guard described in
    # the moduledoc, and removing it turns the limiter into an outage.
    case :ets.lookup(@table, {:seen, hostname}) do
      [{key, touched}] ->
        now = window(window_ms)
        if touched < now, do: :ets.insert(@table, {key, now})
        :ok

      [] ->
        admit(hostname, window(window_ms), burst)
    end
  end

  @doc """
  Marks every recorded `Lagrange.Hosting.Routing.IssuedHostname` seen. Runs once at start;
  public so a test can stand in for a restart.
  """
  @spec load_issued() :: non_neg_integer()
  def load_issued do
    case Ash.read(IssuedHostname, authorize?: false) do
      {:ok, records} ->
        Enum.each(records, &issued(&1.hostname))
        length(records)

      {:error, error} ->
        Logger.warning("routing: issued hostnames unreadable: #{inspect(error)}")
        0
    end
  end

  defp record_issued(hostname) do
    IssuedHostname
    |> Ash.Changeset.for_create(:confirm, %{hostname: hostname}, authorize?: false)
    |> Ash.create(authorize?: false)
    |> case do
      {:ok, _} -> :ok
      {:error, error} -> Logger.warning("routing: issuance not recorded: #{inspect(error)}")
    end
  end

  # One counter for the whole instance rather than per-hostname: the bound that
  # matters is the authority's account-wide rate, and a per-hostname counter
  # would never trip -- each new hostname is its own first request.
  #
  # ⚠️ Decided from this caller's own increment, never a count read back: the
  # returned value is the caller's position, and no two callers share one.
  defp admit(hostname, window, burst) do
    key = {:window, window}
    position = :ets.update_counter(@table, key, {2, 1}, {key, 0})

    if position <= burst do
      request_confirmation(hostname)
      :ok
    else
      {:error, :paced}
    end
  end

  # The window's ordinal since the epoch. Wall clock rather than monotonic: the
  # bucket has to be the same on every process in this node, and a monotonic
  # reading is only comparable against other readings from the same VM start --
  # which these are, but the ordinal is also what a sweep and a human read.
  defp request_confirmation(hostname) do
    if confirm_issuance?(), do: GenServer.cast(__MODULE__, {:confirm, hostname})
  end

  defp window(window_ms), do: div(System.system_time(:millisecond), window_ms)

  defp ready?, do: :ets.whereis(@table) != :undefined

  defp window_ms, do: config(:pacing_window_ms, @default_window_ms)
  defp burst, do: config(:pacing_burst, @default_burst)

  defp config(key, default) do
    Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[key] || default
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [
      :named_table,
      :public,
      :set,
      read_concurrency: true,
      write_concurrency: true
    ])

    Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), @topic)

    if confirm_issuance?(),
      do: {:ok, schedule(%{}), {:continue, :load}},
      else: {:ok, schedule(%{})}
  end

  @impl true
  def handle_continue(:load, state) do
    load_issued()
    {:noreply, state}
  end

  @impl true
  def handle_cast({:confirm, hostname}, state) do
    if :ets.insert_new(@table, {{:confirming, hostname}, true}) do
      Task.start(fn ->
        Process.sleep(@confirm_delay_ms)
        confirm(hostname)
        :ets.delete(@table, {:confirming, hostname})
      end)
    end

    {:noreply, state}
  end

  @impl true
  def handle_info({:issued, hostname}, state) do
    issued(hostname)

    :telemetry.execute([:lagrange, :routing, :issuance, :seen], %{count: 1}, %{hostname: hostname})

    {:noreply, state}
  end

  @impl true
  def handle_info(:sweep, state) do
    sweep()
    {:noreply, schedule(state)}
  end

  @doc """
  Removes closed windows' counters and the seen hostnames untouched for longer
  than `:pacing_seen_ms`. Runs on a timer; public so a test can assert it
  removes something.
  """
  @spec sweep() :: non_neg_integer()
  def sweep do
    if ready?(), do: delete_closed_windows() + delete_untouched_seen(), else: 0
  end

  defp delete_untouched_seen do
    window_ms = window_ms()
    cutoff = window(window_ms) - div(config(:pacing_seen_ms, @default_seen_ms), window_ms)
    :ets.select_delete(@table, [{{{:seen, :_}, :"$1"}, [{:<, :"$1", cutoff}], [true]}])
  end

  # ⚠️ Strictly less than the current window. Deleting the current one would
  # reset the burst mid-window, which is the limiter admitting `2 x burst`.
  defp delete_closed_windows do
    :ets.select_delete(@table, [
      {{{:window, :"$1"}, :_}, [{:<, :"$1", window(window_ms())}], [true]}
    ])
  end

  # Our own proxy on loopback, so the chain is not verified: the question is
  # whether it holds a certificate for this name, not whether to trust it.
  defp presents_certificate?(hostname) do
    {host, port} = @proxy_tls
    name = String.to_charlist(hostname)

    case :ssl.connect(
           host,
           port,
           [server_name_indication: name, verify: :verify_none],
           @confirm_timeout_ms
         ) do
      {:ok, socket} ->
        covers? =
          case :ssl.peercert(socket) do
            {:ok, der} ->
              :public_key.pkix_verify_hostname(:public_key.pkix_decode_cert(der, :otp),
                dns_id: name
              )

            {:error, _} ->
              false
          end

        :ssl.close(socket)
        covers?

      {:error, _} ->
        false
    end
  end

  # Off in `:test` only: a timer sweep would race a test asserting the sweep
  # removed a window. Tests call `sweep/0` themselves.
  defp schedule(state) do
    if periodic?(), do: Process.send_after(self(), :sweep, window_ms())
    state
  end

  defp periodic? do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
    |> Keyword.get(:periodic_sweep?, true)
  end

  # Off in `:test`: a probe would handshake with whatever proxy the machine runs.
  defp confirm_issuance? do
    Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
    |> Keyword.get(:confirm_issuance?, true)
  end
end
