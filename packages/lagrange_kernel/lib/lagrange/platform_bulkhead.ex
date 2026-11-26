defmodule Lagrange.Platform.Bulkhead do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  One extension's children under a supervisor of their own (`platform/FR-339`).
  The first start is the caller's to fail. A supervisor that exits later is logged
  and started again after a delay that doubles, and its exit goes no further.

  Options: `:extension` and `:children`, `:first_delay_ms` (1 s),
  `:longest_delay_ms` (60 s) and `:steady_ms` (5 min), how long a supervisor runs
  before its next exit starts at the first delay again.
  """

  use GenServer

  require Logger

  @defaults [first_delay_ms: 1_000, longest_delay_ms: 60_000, steady_ms: 300_000]

  @doc false
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    opts =
      @defaults
      |> Keyword.merge(opts)
      |> Keyword.update!(:children, fn children ->
        Enum.map(children, &Supervisor.child_spec(&1, []))
      end)

    %{
      id: {__MODULE__, opts[:extension]},
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor,
      shutdown: :infinity
    }
  end

  @doc false
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts)

  @doc false
  @spec children(Supervisor.child_spec() | {module(), term()} | module()) :: [term()]
  def children({__MODULE__, opts}), do: opts[:children]
  def children(spec), do: [spec]

  @impl GenServer
  def init(opts) do
    Process.flag(:trap_exit, true)
    state = opts |> Map.new() |> Map.merge(%{supervisor: nil, delay_ms: opts[:first_delay_ms]})

    case start(state) do
      {:ok, state} -> {:ok, state}
      {:error, reason} -> {:stop, reason}
    end
  end

  # A walker of the tree asks every child of type `:supervisor`.
  @impl GenServer
  def handle_call(:which_children, _from, state) do
    name = supervisor(state.extension)
    {:reply, [{name, state.supervisor || :restarting, :supervisor, [Supervisor]}], state}
  end

  def handle_call(_request, _from, state), do: {:reply, {:error, :badcall}, state}

  @impl GenServer
  def handle_info({:EXIT, pid, reason}, %{supervisor: pid} = state) when is_pid(pid) do
    ran_ms = System.monotonic_time(:millisecond) - state.started_at
    delay_ms = if ran_ms >= state.steady_ms, do: state.first_delay_ms, else: state.delay_ms
    {:noreply, start_later(%{state | supervisor: nil, delay_ms: delay_ms}, reason)}
  end

  def handle_info(:start, state) do
    case start(state) do
      {:ok, state} -> {:noreply, state}
      {:error, reason} -> {:noreply, start_later(state, reason)}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  def terminate(_reason, %{supervisor: nil}), do: :ok

  def terminate(_reason, %{supervisor: pid}) do
    ref = Process.monitor(pid)
    Process.exit(pid, :shutdown)

    receive do
      {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
    end
  end

  defp supervisor(extension), do: Module.concat(__MODULE__, extension)

  defp start(state) do
    options = [strategy: :one_for_one, name: supervisor(state.extension)]

    with {:ok, pid} <- Supervisor.start_link(state.children, options) do
      {:ok, Map.merge(state, %{supervisor: pid, started_at: System.monotonic_time(:millisecond)})}
    end
  end

  defp start_later(%{delay_ms: delay_ms} = state, reason) do
    Logger.error(
      "the children of #{inspect(state.extension)} are down, and start again in " <>
        "#{delay_ms} ms: #{Exception.format_exit(reason)}"
    )

    Process.send_after(self(), :start, delay_ms)
    %{state | delay_ms: min(delay_ms * 2, state.longest_delay_ms)}
  end
end
