defmodule Lagrange.Engine.StageLeases do
  @moduledoc """
  The node's lease keeper: keeps the leases of the stages
  this node runs alive, and only those.

  - **Renews from the Registry.** Every `renew_ms` it renews, in one statement,
    the leases of the run ids in `Lagrange.Engine.StageRunner.Registry`. A stage
    whose waiter died has left the Registry, so its lease lapses and the sweep
    resumes it; renewing every lease of this holder would keep it forever.
  - **Stops what another holder took.** A registered stage whose lease another
    holder now has was resumed elsewhere; it is stopped here, so a stage never
    runs on two nodes.
  - **Expires its holder's leases on shutdown** (it traps exits), so the stages
    resume at once. A crash does not: the stages still run here.
  - **Reports each renewal** as `[:lagrange, :engine, :stage_leases, :renewed]`:
    its `duration` (native units), the `running` and `renewed` counts, and the
    `holder`.
  - **Tolerates the database.** An unreachable tick is logged and skipped; a
    lease has several ticks of slack.

  ⚠️ It boots after `Oban` and before `Lagrange.Engine.StageRunner`'s
  supervisor, so a shutdown stops the stages before it expires their leases.
  """
  @moduledoc tier: :internal
  use GenServer

  require Logger

  alias Lagrange.Engine.StageLease
  alias Lagrange.Engine.StageRunner

  @doc """
  Options, each defaulting to the node's own: `:holder`, `:registry`,
  `:renew_ms`, `:name`. `renew_ms: :infinity` renews only on `tick_now/1`.
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: Keyword.get(opts, :name, __MODULE__))
  end

  @impl true
  def init(opts) do
    Process.flag(:trap_exit, true)

    state = %{
      holder: Keyword.get_lazy(opts, :holder, &StageRunner.holder/0),
      registry: Keyword.get(opts, :registry, StageRunner.registry()),
      renew_ms: Keyword.get_lazy(opts, :renew_ms, fn -> StageRunner.config(:renew_ms) end)
    }

    schedule(state)
    {:ok, state}
  end

  @impl true
  def handle_info(:tick, state) do
    tick(state)
    schedule(state)
    {:noreply, state}
  end

  def handle_info(_other, state), do: {:noreply, state}

  @impl true
  def terminate(reason, state) do
    if shutdown?(reason), do: guarded("expire", fn -> StageLease.expire_all(state.holder) end)
    :ok
  end

  @doc "Runs one tick now, without waiting for the timer."
  @spec tick_now(GenServer.server()) :: :ok
  def tick_now(server \\ __MODULE__), do: GenServer.call(server, :tick_now)

  @impl true
  def handle_call(:tick_now, _from, state) do
    tick(state)
    {:reply, :ok, state}
  end

  defp tick(state) do
    case StageRunner.running(state.registry) do
      [] ->
        :ok

      running ->
        guarded("renew", fn ->
          started = Lagrange.Engine.Clock.monotonic_time()
          renewed = StageLease.renew_all(running, state.holder)

          :telemetry.execute(
            [:lagrange, :engine, :stage_leases, :renewed],
            %{
              duration: Lagrange.Engine.Clock.monotonic_time() - started,
              running: length(running),
              renewed: length(renewed)
            },
            %{holder: state.holder}
          )

          (running -- renewed)
          |> StageLease.held_by_others(state.holder)
          |> Enum.each(fn run_id ->
            Logger.warning(
              "agents: stopping the stage of run #{run_id} here: another node holds its lease"
            )

            StageRunner.stop(run_id, state.registry)
          end)
        end)
    end
  end

  defp guarded(what, fun) do
    fun.()
    :ok
  rescue
    error ->
      Logger.warning("agents: stage lease #{what} skipped: #{Exception.message(error)}")
      :ok
  catch
    :exit, reason ->
      Logger.warning("agents: stage lease #{what} skipped: #{inspect(reason)}")
      :ok
  end

  defp shutdown?(:normal), do: true
  defp shutdown?(:shutdown), do: true
  defp shutdown?({:shutdown, _}), do: true
  defp shutdown?(_crash), do: false

  defp schedule(%{renew_ms: :infinity}), do: :ok
  defp schedule(state), do: Process.send_after(self(), :tick, state.renew_ms)
end
