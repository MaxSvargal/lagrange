defmodule Lagrange.Hosting.ApplicationLiveness do
  @moduledoc """
  Whether a running sandbox's application answers on the address the edge
  dials, and starting it until it does (`sandbox/FR-284`, `sandbox/FR-285`).
  """
  require Ash.Query

  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.RoutingTargets

  @connect_timeout_ms 2_000
  @held_ms 500
  @hold_ms 600_000
  @poll_ms 2_000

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

  @spec hold(struct()) :: :ok | {:error, term()}
  def hold(record) do
    deadline = System.monotonic_time(:millisecond) + Keyword.get(config(), :hold_ms, @hold_ms)
    await(record, deadline, Keyword.get(config(), :poll_ms, @poll_ms))
  end

  defp await(record, deadline, poll_ms) do
    cond do
      answers?(record) -> :ok
      MaterializedApp.build_state(record) == :failing -> {:error, :compile_failed}
      System.monotonic_time(:millisecond) >= deadline -> {:error, :not_answering}
      true -> await_again(record, deadline, poll_ms)
    end
  end

  defp await_again(record, deadline, poll_ms) do
    Process.sleep(poll_ms)
    await(record, deadline, poll_ms)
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
