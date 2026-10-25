defmodule Axonn.Platform.Drain do
  @moduledoc """
  The outgoing node's stop (`deployment/FR-070`, `deployment/FR-071/S4`).
  `SIGTERM` starts the drain: the node stops serving, waits for the edge to
  notice, and pauses its job queues. When the supervisor stops this process,
  it waits for executing jobs and running stages within their windows, then
  hands the jobs still executing back to `available` for the other node.

  Options: `:oban` (default `Oban`), `:stages`, a function returning the run
  ids whose stages run here (default none), `:health_interval_ms` (1 s),
  `:job_window_ms` (60 s), `:stage_window_ms` (10 min), `:signal`, whether to
  take `SIGTERM` from `:erl_signal_handler` (default `true`).
  """

  use GenServer

  require Logger

  @defaults [
    oban: Oban,
    stages: nil,
    health_interval_ms: 1_000,
    job_window_ms: 60_000,
    stage_window_ms: 600_000,
    signal: true
  ]
  @poll_ms 100
  @hand_back_ms 5_000
  @margin_ms 30_000

  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    opts = Keyword.merge(@defaults, opts)

    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      shutdown:
        opts[:health_interval_ms] * 2 + max(opts[:job_window_ms], opts[:stage_window_ms]) +
          @hand_back_ms + @margin_ms
    }
  end

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts),
    do: GenServer.start_link(__MODULE__, Keyword.merge(@defaults, opts), name: __MODULE__)

  @doc "Stops serving and pauses this node's queues. Idempotent."
  @spec begin() :: :ok
  def begin, do: GenServer.call(__MODULE__, :begin, :infinity)

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)
    if opts[:signal], do: Axonn.Platform.Drain.Signal.install()
    {:ok, Map.new(opts)}
  end

  @impl true
  def handle_call(:begin, _from, state), do: {:reply, :ok, start_drain(state)}

  @impl true
  def terminate(_reason, state) do
    state = start_drain(state)
    now = System.monotonic_time(:millisecond)

    [
      Task.async(fn -> await(fn -> executing(state) == [] end, now + state.job_window_ms) end),
      Task.async(fn -> await(fn -> stages(state) == [] end, now + state.stage_window_ms) end)
    ]
    |> Task.await_many(:infinity)

    hand_back(state)
  end

  defp start_drain(%{started?: true} = state), do: state

  defp start_drain(state) do
    if Axonn.Platform.Serving.serving?() do
      :ok = Axonn.Platform.Serving.stop()
      Process.sleep(state.health_interval_ms * 2)
    end

    :ok = Oban.pause_all_queues(state.oban, local_only: true)
    Map.put(state, :started?, true)
  end

  defp hand_back(state) do
    case executing(state) do
      [] ->
        :ok

      ids ->
        Enum.each(ids, &Oban.cancel_job(state.oban, &1))
        await(fn -> not Enum.any?(executing(state), &(&1 in ids)) end, deadline(@hand_back_ms))
        Enum.each(ids, &Oban.retry_job(state.oban, &1))
        Logger.warning("drain handed back #{length(ids)} executing job(s): #{inspect(ids, charlists: :as_lists)}")
    end
  end

  defp executing(state),
    do: state.oban |> Oban.check_all_queues() |> Enum.flat_map(& &1.running)

  defp stages(%{stages: nil}), do: []
  defp stages(%{stages: fun}), do: fun.()

  defp deadline(ms), do: System.monotonic_time(:millisecond) + ms

  defp await(done?, deadline) do
    cond do
      done?.() -> :ok
      System.monotonic_time(:millisecond) >= deadline -> :timeout
      true ->
        Process.sleep(@poll_ms)
        await(done?, deadline)
    end
  end
end
