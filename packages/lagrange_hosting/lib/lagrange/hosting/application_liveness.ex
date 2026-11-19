defmodule Lagrange.Hosting.ApplicationLiveness do
  @moduledoc """
  Whether a running sandbox's application answers on the address the edge
  dials, starting it until it does (`sandbox/FR-284`, `sandbox/FR-285`), and
  settling the sandbox `failed` when it cannot (`sandbox/FR-304`).
  """
  require Ash.Query

  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.RoutingTargets
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.StartRepair

  @connect_timeout_ms 2_000
  @held_ms 500
  @hold_ms 600_000
  @poll_ms 2_000
  @log_lines 40
  @log_chars 4_096

  @doc "The address the edge dials for `record`."
  @spec address(struct()) :: String.t() | nil
  def address(record) do
    env_ref = record.environment_ref
    Map.get(RoutingTargets.upstreams([env_ref]), env_ref) || record.address
  end

  @spec answers?(struct() | String.t() | nil) :: boolean()
  def answers?(address) when is_binary(address) do
    with [host, port] <- String.split(address, ":", parts: 2),
         {port, ""} <- Integer.parse(port),
         {:ok, socket} <-
           :gen_tcp.connect(
             String.to_charlist(host),
             port,
             [:binary, active: false],
             @connect_timeout_ms
           ) do
      held?(socket)
    else
      _refused -> false
    end
  end

  def answers?(nil), do: false
  def answers?(record) when is_struct(record), do: answers?(address(record))

  # A Beam sandbox's port is the platform's forwarder, which accepts whether
  # or not the application listens and closes at once when it does not.
  defp held?(socket) do
    case :gen_tcp.recv(socket, 0, @held_ms) do
      {:error, :timeout} -> true
      {:ok, _bytes} -> true
      {:error, _closed} -> false
    end
  after
    :gen_tcp.close(socket)
  end

  @doc """
  Starts `record`'s application from what the probe reads and holds until it
  answers, its compile fails, or the hold ends.
  """
  @spec start(struct()) :: :ok | :nothing_built | {:error, term()}
  def start(record) do
    with {:ok, reading} <- MaterializedApp.probe(record) do
      start_from(record, reading)
    end
  end

  @spec start_from(struct(), MaterializedApp.probe()) ::
          :ok | :nothing_built | {:error, term()}
  def start_from(_record, :nothing_built), do: :nothing_built

  def start_from(record, reading) do
    with :ok <- MaterializedApp.start_from(record, reading), do: hold(record)
  end

  @doc """
  Holds until `record`'s application answers, and settles the record
  `failed` when the application exited or never answered (`sandbox/FR-304`).

  The cause is `:application_failed`, the tenant's, so
  `Lagrange.Hosting.Workers.ColdStartWorker` does not relaunch it, and
  `failure_detail` carries the end of the application's log. A compile
  failure in a server that still runs is the owner's preview to read, and
  leaves the record as it is.
  """
  @spec hold(struct()) :: :ok | {:error, term()}
  def hold(record) do
    hold_ms = hold_ms()
    deadline = System.monotonic_time(:millisecond) + hold_ms

    record
    |> await(deadline, Keyword.get(config(), :poll_ms, @poll_ms))
    |> settle(record, hold_ms)
  end

  @doc false
  @spec hold_ms() :: non_neg_integer()
  def hold_ms, do: Keyword.get(config(), :hold_ms, @hold_ms)

  # The start forks the server before it returns, so a poll finds it. Nothing
  # running counts as an exit only on two polls in a row, because a stop and
  # start by another caller, a publish or a restore, leaves a gap between.
  defp await(record, deadline, poll_ms, missed \\ false) do
    cond do
      answers?(record) -> :ok
      MaterializedApp.probe(record) == {:ok, :start} -> missed(record, deadline, poll_ms, missed)
      MaterializedApp.build_state(record) == :failing -> {:error, :compile_failed}
      System.monotonic_time(:millisecond) >= deadline -> {:error, :not_answering}
      true -> await_again(record, deadline, poll_ms, false)
    end
  end

  defp missed(_record, _deadline, _poll_ms, true), do: {:error, :exited}
  defp missed(record, deadline, poll_ms, false), do: await_again(record, deadline, poll_ms, true)

  defp settle({:error, cause} = failed, record, hold_ms)
       when cause in [:exited, :not_answering] do
    with {:ok, %{state: :running} = current} <-
           Ash.get(SandboxRecord, record.id, authorize?: false) do
      Ash.update(current, %{reason: :application_failed, detail: detail(record, cause, hold_ms)},
        action: :mark_failed,
        authorize?: false
      )
    end

    failed
  end

  defp settle(:ok, record, _hold_ms) do
    StartRepair.record_migration_failure(record)
  end

  defp settle(result, _record, _hold_ms), do: result

  defp detail(record, cause, hold_ms) do
    said =
      case cause do
        :exited -> "the application exited after its start"
        :not_answering -> "the application did not answer within #{div(hold_ms, 1_000)} s"
      end

    case MaterializedApp.log_tail(record, @log_lines) do
      nil -> said
      tail -> said <> "\n" <> String.slice(tail, -@log_chars, @log_chars)
    end
  end

  defp await_again(record, deadline, poll_ms, missed) do
    Process.sleep(poll_ms)
    await(record, deadline, poll_ms, missed)
  end

  @doc "Whether `sandbox_id`'s last application record found nothing built (`sandbox/FR-286`)."
  @spec nothing_built?(String.t()) :: boolean()
  def nothing_built?(sandbox_id) do
    OperationRecord
    |> Ash.Query.filter(sandbox_ref == ^sandbox_id and action == :start)
    |> Ash.Query.sort(occurred_at: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read!(authorize?: false)
    |> case do
      [%{failure_detail: "nothing_to_start"}] -> true
      _other -> false
    end
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])
end
