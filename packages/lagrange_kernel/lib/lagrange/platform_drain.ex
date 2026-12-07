defmodule Lagrange.Platform.Drain do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  A release slot's hand-over (`deployment/FR-070`, `deployment/FR-071`).

  Outgoing: `SIGTERM` starts the drain. The node stops serving, waits for the
  edge to notice, and pauses its job queues. When the supervisor stops this
  process, it waits for executing jobs and running stages within their
  windows, tells the sibling its jobs are released once the job wait ends,
  then hands the jobs still executing back to `available`.

  Incoming: with `start_paused` configured, `paused/1` starts every queue
  paused, and this process resumes them once the sibling has released its
  jobs, has gone, or the job window has passed; at once when no sibling is
  connected. Once resumed and while not draining, it resumes them again
  whenever its Oban instance restarts paused (`deployment/FR-2219`).

  Options: `:oban` (default `Oban`), `:stages`, a function returning the run
  ids whose stages run here (default none), `:health_interval_ms` (1 s),
  `:job_window_ms` (60 s), `:stage_window_ms` (10 min), `:signal`, whether to
  take `SIGTERM` from `:erl_signal_handler` (default `true`), `:start_paused`
  (default the `config :lagrange_kernel, Lagrange.Platform.Drain` value),
  `:siblings` (default `&Node.list/0`) and `:name`.
  """
  @moduledoc tier: :public

  use GenServer

  require Logger

  @defaults [
    oban: Oban,
    stages: nil,
    health_interval_ms: 1_000,
    job_window_ms: 60_000,
    stage_window_ms: 600_000,
    signal: true,
    siblings: &Node.list/0,
    name: __MODULE__
  ]
  @topic "lagrange:drain"
  @old_topic "axonn:drain"
  @poll_ms 100
  @hand_back_ms 5_000
  @margin_ms 30_000

  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    opts = Keyword.merge(@defaults, opts)

    %{
      id: opts[:name],
      start: {__MODULE__, :start_link, [opts]},
      shutdown:
        opts[:health_interval_ms] * 2 + max(opts[:job_window_ms], opts[:stage_window_ms]) +
          @hand_back_ms + @margin_ms
    }
  end

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    opts = Keyword.merge(@defaults, opts)
    GenServer.start_link(__MODULE__, opts, name: opts[:name])
  end

  @doc "Stops serving and pauses this node's queues. Idempotent."
  @spec begin() :: :ok
  def begin, do: GenServer.call(__MODULE__, :begin, :infinity)

  @doc false
  @spec paused(keyword()) :: keyword()
  def paused(oban) do
    if start_paused?() and is_list(oban[:queues]) do
      Keyword.update!(oban, :queues, fn queues ->
        Enum.map(queues, fn
          {queue, limit} when is_integer(limit) -> {queue, limit: limit, paused: true}
          {queue, opts} -> {queue, Keyword.put(opts, :paused, true)}
        end)
      end)
    else
      oban
    end
  end

  defp start_paused?,
    do: Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])[:start_paused] == true

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)
    if opts[:signal], do: Lagrange.Platform.Drain.Signal.install()
    state = Map.new(opts)

    for topic <- [@topic, @old_topic],
        do: :ok = Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), topic)

    if Keyword.get_lazy(opts, :start_paused, &start_paused?/0),
      do: {:ok, state |> watch() |> hold()},
      else: {:ok, state}
  end

  defp watch(state) do
    case Oban.whereis(state.oban) do
      nil ->
        _ = Process.send_after(self(), :oban_back, state.health_interval_ms)
        state

      pid ->
        Map.put(state, :watch, Process.monitor(pid))
    end
  end

  defp hold(state) do
    _ = :net_kernel.monitor_nodes(true)

    timer =
      Process.send_after(self(), :resume, state.health_interval_ms * 2 + state.job_window_ms)

    state = Map.put(state, :held, timer)
    if state.siblings.() == [], do: resume(state), else: state
  end

  @impl true
  def handle_call(:begin, _from, state), do: {:reply, :ok, start_drain(state)}

  @impl true
  def handle_info({:jobs_released, from}, state) when from != self(),
    do: {:noreply, resume(state)}

  def handle_info({:nodedown, _node}, state), do: {:noreply, resume(state)}
  def handle_info(:resume, state), do: {:noreply, resume(state)}

  def handle_info({:DOWN, ref, :process, _pid, _reason}, %{watch: ref} = state) do
    _ = Process.send_after(self(), :oban_back, state.health_interval_ms)
    {:noreply, Map.delete(state, :watch)}
  end

  def handle_info(:oban_back, state), do: {:noreply, oban_back(state)}
  def handle_info(_message, state), do: {:noreply, state}

  defp resume(%{held: timer} = state) do
    _ = Process.cancel_timer(timer)
    if state[:started?] != true, do: :ok = Oban.resume_all_queues(state.oban, local_only: true)
    Map.delete(state, :held)
  end

  defp resume(state), do: state

  defp oban_back(state) do
    state = if Map.has_key?(state, :watch), do: state, else: watch(state)

    if Map.has_key?(state, :watch) and not Map.has_key?(state, :held) and
         state[:started?] != true and not running?(state) do
      _ = Process.send_after(self(), :oban_back, state.health_interval_ms)
    end

    state
  end

  defp running?(state) do
    queues = Oban.check_all_queues(state.oban)

    cond do
      length(queues) < length(Oban.config(state.oban).queues) ->
        false

      Enum.any?(queues, & &1.paused) ->
        _ = Oban.resume_all_queues(state.oban, local_only: true)
        false

      true ->
        true
    end
  catch
    _kind, _reason -> false
  end

  @impl true
  def terminate(_reason, state) do
    state = start_drain(state)
    now = System.monotonic_time(:millisecond)
    me = self()

    [
      Task.async(fn ->
        await(fn -> executing(state) == [] end, now + state.job_window_ms)

        for topic <- [@topic, @old_topic],
            do:
              Phoenix.PubSub.broadcast(
                Lagrange.Platform.Config.pubsub(),
                topic,
                {:jobs_released, me}
              )
      end),
      Task.async(fn -> await(fn -> stages(state) == [] end, now + state.stage_window_ms) end)
    ]
    |> Task.await_many(:infinity)

    hand_back(state)
  end

  defp start_drain(%{started?: true} = state), do: state

  defp start_drain(state) do
    if Lagrange.Platform.Serving.serving?() do
      :ok = Lagrange.Platform.Serving.stop()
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

        Logger.warning(
          "drain handed back #{length(ids)} executing job(s): #{inspect(ids, charlists: :as_lists)}"
        )
    end
  end

  defp executing(state),
    do: state.oban |> Oban.check_all_queues() |> Enum.flat_map(& &1.running)

  defp stages(%{stages: nil}), do: []
  defp stages(%{stages: fun}), do: fun.()

  defp deadline(ms), do: System.monotonic_time(:millisecond) + ms

  defp await(done?, deadline) do
    cond do
      done?.() ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        :timeout

      true ->
        Process.sleep(@poll_ms)
        await(done?, deadline)
    end
  end
end
