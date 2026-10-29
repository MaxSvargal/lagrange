defmodule Lagrange.Hosting.RefusalCollector do
  @moduledoc """
  Turns `ex_sandbox`'s refusal telemetry into `Lagrange.Hosting.HostRequest`
  records.

  ## The handler counts; the flush writes

  `[:ex_sandbox, :egress, :refused]` fires once per refused connection, in
  the acceptor's process. The handler only bumps an ETS counter keyed by
  `{owner_ref, sandbox_id, host, port}`. Every flush interval (5 seconds) this
  process takes each counter and records it with one `:record` upsert
  carrying the count, so an application looping on a blocked host costs one
  write per flush, not one per connection.

  ## Resolved in the flush, not in the handler

  The event names a sandbox and an opaque owner. The flush reads the
  sandbox's registry row, then its environment's project, and drops a
  counter whose owner is not the row's: a sandbox id the platform does not
  hold, or one reported under another owner, records nothing.

  ## A destination no grant could open records nothing

  A connection to loopback, a private range or the cloud metadata endpoint
  is refused for every environment, and `Lagrange.Hosting.NetworkGrant` refuses
  to grant it. A card for one would offer an Allow that cannot work, and an
  application's own test run reaching `127.0.0.1:<ephemeral>` would fill the
  studio with them. The flush classifies each counter with the library's
  `Allowlist.classify/2`, the parser grants use, and drops a classed one.

  ## ⚠️ The handler never raises

  `:telemetry` detaches a handler that raises, which would end collection
  silently. A counter bumped while this process is restarting (no table) is
  dropped instead.
  """
  use GenServer

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.SandboxRecord
  alias ExSandbox.Egress.Allowlist
  alias ExSandbox.Egress.HostAliases

  @table __MODULE__
  @handler_id "lagrange-hosting-sandbox-refusal-collector"
  @event [:ex_sandbox, :egress, :refused]
  @default_flush_ms 5_000

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @doc "Records every counter now, returning how many upserts were made."
  @spec flush() :: non_neg_integer()
  def flush, do: GenServer.call(__MODULE__, :flush, 60_000)

  @doc false
  def handle_event(@event, measurements, metadata, _config) do
    key = {metadata.owner_ref, metadata.sandbox_id, host(metadata), metadata.port}
    :ets.update_counter(@table, key, {2, Map.get(measurements, :count, 1)}, {key, 0})
    :ok
  rescue
    _no_table_or_malformed -> :ok
  end

  defp host(%{names: [name | _]}), do: name
  defp host(%{address: address}), do: address |> :inet.ntoa() |> to_string()

  @impl true
  def init(opts) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    :telemetry.detach(@handler_id)
    :ok = :telemetry.attach(@handler_id, @event, &__MODULE__.handle_event/4, nil)

    interval =
      Keyword.get_lazy(opts, :flush_ms, fn ->
        Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[:flush_ms] || @default_flush_ms
      end)

    {:ok, schedule(%{interval: interval})}
  end

  @impl true
  def handle_info(:flush, state) do
    record_all()
    {:noreply, schedule(state)}
  end

  @impl true
  def handle_call(:flush, _from, state), do: {:reply, record_all(), state}

  @impl true
  def terminate(_reason, _state), do: :telemetry.detach(@handler_id)

  defp schedule(%{interval: interval} = state) do
    Process.send_after(self(), :flush, interval)
    state
  end

  # `:ets.take/2` per key: an increment landing after the take starts a new
  # counter for the next flush instead of being lost to a delete.
  defp record_all do
    counters =
      for {key, _count} <- :ets.tab2list(@table),
          [{^key, count}] <- [:ets.take(@table, key)],
          do: {key, count}

    record(counters)
  rescue
    error ->
      Logger.warning("refused hosts not recorded: #{Exception.message(error)}")
      0
  end

  defp record([]), do: 0

  defp record(counters) do
    seen_at = DateTime.utc_now()
    aliases = HostAliases.detect()

    counters =
      Enum.reject(counters, fn {{_, _, host, _}, _} -> Allowlist.classify(host, aliases) end)

    projects = projects_by_sandbox(for {{_owner, id, _host, _port}, _n} <- counters, do: id)

    Enum.count(counters, fn {{owner_ref, sandbox_id, host, port}, count} ->
      case {Map.get(projects, sandbox_id), to_string(owner_ref)} do
        {{owner, project_ref}, owner} ->
          upsert(project_ref, host, port, count, seen_at)

        _unknown_or_other_owner ->
          false
      end
    end)
  end

  # `{owner_ref, project_ref}` per sandbox id, in two reads for the whole flush.
  defp projects_by_sandbox(sandbox_ids) do
    records =
      SandboxRecord
      |> Ash.Query.filter(id in ^Enum.uniq(sandbox_ids))
      |> Ash.Query.select([:id, :owner_ref, :environment_ref])
      |> Ash.read!(authorize?: false)

    project_of =
      Environment
      |> Ash.Query.filter(id in ^Enum.map(records, & &1.environment_ref))
      |> Ash.Query.select([:id, :project_id])
      |> Ash.read!(authorize?: false)
      |> Map.new(&{to_string(&1.id), &1.project_id})

    for record <- records,
        project_ref = project_of[record.environment_ref],
        project_ref != nil,
        into: %{},
        do: {record.id, {to_string(record.owner_ref), project_ref}}
  end

  defp upsert(project_ref, host, port, count, seen_at) do
    case Lagrange.Hosting.record_host_request(
           %{
             project_ref: project_ref,
             host: host,
             port: port,
             origin: :refused,
             count: count,
             seen_at: seen_at
           },
           authorize?: false
         ) do
      {:ok, _request} ->
        true

      {:error, error} ->
        Logger.info("refused host #{host}:#{port} not recorded: #{Exception.message(error)}")
        false
    end
  end
end
