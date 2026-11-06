defmodule Lagrange.Hosting.StatusWatcher do
  @moduledoc """
  One process per environment per node, reading that environment's sandbox
  state and announcing it when it changes.

  ## What this replaces, and the property that matters

  Until this module, every session displaying a project read every one of its
  environments once a second, forever, and told its own surface the answer
  whether or not the answer had moved. Two tabs on one project paid for the
  same row twice; a project nobody touched for an hour paid 3 600 times for a
  state that never changed.

  The cost here is a function of **environments and transitions**. A second
  viewer of an environment already being watched adds no read at all -- it
  attaches to the process that is already reading -- and an environment whose
  state does not move produces no message, no diff and no telemetry after the
  reading that first established it.

  ## Lifetime

  `subscribe/2` starts a watcher if none is running, monitors the caller, and
  hands back the last state the watcher published so a surface has something to
  show without waiting a cycle. The watcher exits when its last monitored
  subscriber goes away -- there is no timeout and no
  sweeper, because a monitor already answers the question exactly.

  ## ⚠️ A watcher never provisions

  Unchanged: the read path calls
  `Lagrange.Hosting.environment_sandbox_state/1` and nothing else, so an
  environment with no sandbox reports `:absent` for as long as anyone watches
  it. The sandbox arrives when a person acts on a surface built to ask for one.

  ## What a subscriber receives

  On the topic it supplied, and only when something happened:

    * `{:sandbox_state, environment_id, %{state:, checked_at:, address:, hostname:, build:, progress:}}` --
      the state changed, or the application inside it stopped or started
      building. `checked_at` is what the staleness disclosure is computed
      against and is deliberately **not** rendered: a changing timestamp in the
      DOM would reintroduce the diff volume this module exists to remove.
    * `{:sandbox_state_overdue, environment_id}` -- a read this watcher expected
      has not come back within its interval plus the grace, so the last state is
      still true as far as anyone knows but is not confirmed.

  A subscriber should also monitor the pid `subscribe/2` returns. A watcher that
  dies is the other way a displayed state stops being current, and the monitor
  is what makes that case indistinguishable from the overdue one on the surface.
  """
  @moduledoc tier: :public

  use GenServer

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.StatusWatcher.Cadence
  alias Lagrange.Scope
  alias Lagrange.Hosting.Telemetry

  @registry __MODULE__.Registry
  @supervisor __MODULE__.Supervisor

  @typedoc """
  What a subscriber is handed on attaching.

  `sandbox_state` is `nil` when no read has returned yet, and that is its own
  disclosure rather than a state: "nothing has looked" is distinct from every
  state a sandbox can be in.
  """
  @type published :: %{
          environment_id: String.t(),
          sandbox_state: ExSandbox.Mechanism.status() | :absent | nil,
          mechanism: module() | nil,
          checked_at: DateTime.t() | nil,
          address: String.t() | nil,
          hostname: String.t() | nil,
          build: Lagrange.Hosting.MaterializedApp.t() | nil,
          progress: Lagrange.Hosting.MaterializedApp.progress() | nil,
          overdue?: boolean(),
          watcher: pid()
        }

  @typedoc """
  What one transition announces.

  A map rather than a widening tuple: `address` joined `state` and `checked_at`
  when the preview gained a frame to point somewhere, and `build` joined them
  when the application inside the sandbox gained a compile that could fail.
  Each of those as another positional element is a message whose
  meaning depends on counting.

  `build` is `nil` for every environment whose stack has no materialized
  application, which is most of them; `Lagrange.Hosting.MaterializedApp` holds
  what the other three values mean.
  """
  @type transition :: %{
          state: ExSandbox.Mechanism.status() | :absent | nil,
          checked_at: DateTime.t(),
          address: String.t() | nil,
          hostname: String.t() | nil,
          build: Lagrange.Hosting.MaterializedApp.t() | nil,
          progress: Lagrange.Hosting.MaterializedApp.progress() | nil
        }

  defstruct [
    :environment,
    :tenant_id,
    :topic,
    :mechanism,
    :sandbox_state,
    :checked_at,
    :address,
    :hostname,
    :build,
    :progress,
    :reading,
    :timer,
    :overdue_timer,
    subscribers: %{},
    overdue?: false
  ]

  # -- Public API -----------------------------------------------------------

  @doc """
  Attaches the calling process to `environment_id`'s watcher, starting one if
  this node has none.

  Authorizes the caller once, here, through the same `Actor.build/1`
  seam the product port's `preview/2` used: an environment that does not exist and one
  belonging to another organization refuse identically, `{:error, :not_found}`.

  The watcher's own later reads are unauthorized, deliberately and for the
  reason `ensure_sandbox_for_environment/2` gives for the same shape: the
  organization check already happened, on this call, and re-running it every
  cycle would put an authorized read back on the clock -- which is the cost this
  module exists to remove.
  """
  @spec subscribe(Scope.t(), String.t()) :: {:ok, published()} | {:error, :not_found}
  def subscribe(%Scope{} = scope, environment_id) do
    actor = Actor.build(scope)
    tenant_id = Scope.tenant_id(scope)

    with {:ok, environment} <- Hosting.get_environment(environment_id, actor: actor),
         {:ok, published} <-
           attach(environment, tenant_id, Lagrange.Hosting.topic(tenant_id), self()) do
      {:ok, published}
    else
      _refused -> {:error, :not_found}
    end
  end

  @doc """
  Detaches the calling process. The watcher exits if it was the last one.

  Not required for correctness -- a subscriber that simply dies is removed by
  its monitor -- and used where a live process stops displaying an environment
  without ending, which is what a LiveView navigating between projects does.
  """
  @spec unsubscribe(String.t()) :: :ok
  def unsubscribe(environment_id) do
    case whereis(environment_id) do
      nil -> :ok
      pid -> GenServer.cast(pid, {:unsubscribe, self()})
    end
  end

  @doc """
  Tells the watcher its cached state is not trustworthy, because the
  platform just did something to the sandbox.

  A confirmed `:absent` is not re-read on a timer -- an environment with no
  sandbox cannot grow one without an act the platform itself performs -- so
  this message is what makes a start visible immediately rather than at the
  next tick.
  """
  @spec invalidate(String.t()) :: :ok
  def invalidate(environment_id) do
    case whereis(environment_id) do
      nil -> :ok
      pid -> GenServer.cast(pid, :invalidate)
    end
  end

  @doc "The watcher for `environment_id` on this node, or `nil`."
  @spec whereis(String.t()) :: pid() | nil
  def whereis(environment_id) do
    case Registry.lookup(@registry, environment_id) do
      [{pid, _}] -> pid
      [] -> nil
    end
  end

  @doc false
  # ⚠️ **`:temporary`, and the default would be a defect.** A watcher exits
  # `:normal` when its last subscriber leaves; a `:permanent` one would restart
  # and keep reading for nobody.
  #
  # Each restart also counts against `DynamicSupervisor`'s `max_restarts`, so a
  # few environments closing at once would take the supervisor down. Nothing is
  # lost: the next `subscribe/2` starts a fresh watcher.
  def child_spec(opts) do
    opts
    |> super()
    |> Map.put(:restart, :temporary)
  end

  @doc false
  def start_link(opts) do
    environment = Keyword.fetch!(opts, :environment)
    GenServer.start_link(__MODULE__, opts, name: via(environment.id))
  end

  defp via(environment_id), do: {:via, Registry, {@registry, environment_id}}

  # A watcher that is already stopping can win the `already_started` race and
  # then be gone by the time the call lands. One retry is enough: the second
  # `start_child` cannot find the dead registration, so it starts a fresh
  # watcher rather than racing again.
  defp attach(environment, tenant_id, topic, subscriber, retry? \\ true) do
    with {:ok, pid} <- ensure_started(environment, tenant_id, topic) do
      {:ok, GenServer.call(pid, {:subscribe, subscriber})}
    end
  catch
    :exit, _reason when retry? -> attach(environment, tenant_id, topic, subscriber, false)
    :exit, reason -> {:error, reason}
  end

  defp ensure_started(environment, tenant_id, topic) do
    spec =
      {__MODULE__,
       environment: environment,
       tenant_id: tenant_id,
       topic: topic,
       carried: Lagrange.Owner.carry()}

    case DynamicSupervisor.start_child(@supervisor, spec) do
      {:ok, pid} -> {:ok, pid}
      {:error, {:already_started, pid}} -> {:ok, pid}
      {:error, reason} -> {:error, reason}
    end
  end

  # -- Server ---------------------------------------------------------------

  @impl GenServer
  def init(opts) do
    Lagrange.Owner.adopt(Keyword.get(opts, :carried))
    environment = Keyword.fetch!(opts, :environment)
    tenant_id = Keyword.fetch!(opts, :tenant_id)
    topic = Keyword.fetch!(opts, :topic)

    mechanism =
      case Lagrange.Hosting.Registry.fetch(environment.target_stack) do
        {:ok, mechanism} -> mechanism
        {:error, _unknown_stack} -> nil
      end

    # Once per watcher, not once per read. The value is
    # `Registry.fetch(environment.target_stack)` and cannot change while this
    # process lives, so emitting it on a cycle reported no news at all.
    if mechanism, do: Telemetry.preview_mechanism_resolved(tenant_id, environment, mechanism)

    state = %__MODULE__{
      environment: environment,
      tenant_id: tenant_id,
      topic: topic,
      mechanism: mechanism
    }

    # ⚠️ Trapped so `terminate/2` runs at all, and `terminate/2` exists for one
    # reason: see it.
    Process.flag(:trap_exit, true)

    {:ok, state, {:continue, :read}}
  end

  # ⚠️ Otherwise the read child, which holds the connection, outlives this
  # process: `start_read/1` monitors it without linking, so nothing stops it.
  #
  # Left running, it spends a connection and a container call on an answer
  # nobody will read, and in tests it surfaces as a `DBConnection` owner-exited
  # error under a later test.
  #
  # Killed rather than asked: the child has no shutdown protocol, and a result
  # with no destination has nothing to salvage.
  @impl GenServer
  def terminate(_reason, %{reading: {pid, _ref}}) do
    Process.exit(pid, :kill)
    :ok
  end

  def terminate(_reason, _idle), do: :ok

  @impl GenServer
  def handle_continue(:read, state), do: {:noreply, start_read(state)}

  @impl GenServer
  def handle_call({:subscribe, subscriber}, _from, state) do
    {:reply, publish_shape(state), track(state, subscriber)}
  end

  @impl GenServer
  def handle_cast({:unsubscribe, subscriber}, state) do
    state
    |> drop(subscriber)
    |> stop_when_unwatched()
  end

  def handle_cast(:invalidate, state) do
    # Cancel the pending tick rather than letting both fire: the platform just
    # acted, so the answer wanted is the one after the act, not one more read
    # of the state before it.
    {:noreply, state |> cancel_timer() |> start_read()}
  end

  @impl GenServer
  def handle_info({:read_result, pid, sandbox_state}, %{reading: {pid, ref}} = state) do
    Process.demonitor(ref, [:flush])

    {:noreply,
     %{state | reading: nil}
     |> cancel_overdue()
     |> record(sandbox_state)
     |> schedule_next()
     |> landed()}
  end

  # The reader process died without answering. The environment is not unknown
  # *to the mechanism* -- it is unknown to us, which is the same disclosure and
  # is why a read failure does not take the watcher down with it.
  def handle_info({:DOWN, ref, :process, pid, _reason}, %{reading: {pid, ref}} = state) do
    {:noreply,
     %{state | reading: nil}
     |> cancel_overdue()
     |> record({:unknown, nil, nil})
     |> schedule_next()
     |> landed()}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    case Map.pop(state.subscribers, ref) do
      {nil, _} -> {:noreply, state}
      {_subscriber, remaining} -> stop_when_unwatched(%{state | subscribers: remaining})
    end
  end

  def handle_info(:tick, state), do: {:noreply, %{state | timer: nil} |> start_read()}

  def handle_info({:overdue, ref}, %{reading: {_pid, ref}, overdue?: false} = state) do
    broadcast(state, {:sandbox_state_overdue, state.environment.id})
    {:noreply, %{state | overdue_timer: nil, overdue?: true}}
  end

  def handle_info({:overdue, _stale_ref}, state), do: {:noreply, state}

  def handle_info(_message, state), do: {:noreply, state}

  # -- Reading --------------------------------------------------------------

  # The read runs in a monitored child rather than in the watcher. A mechanism
  # that hangs would otherwise hang `subscribe/2` -- which a LiveView calls
  # during mount -- and would leave nothing able to notice that the read is
  # overdue, since the process that would notice is the one that is stuck.
  defp start_read(%{reading: {_pid, _ref}} = state), do: state

  defp start_read(state) do
    parent = self()
    carried = Lagrange.Owner.carry()
    environment_id = state.environment.id

    {pid, ref} =
      spawn_monitor(fn ->
        Lagrange.Owner.adopt(carried)
        sandbox_state = Hosting.environment_sandbox_state(environment_id)

        # ⚠️ Read here, in the child, never in the watcher: it runs `tail` in the
        # container, so a sandbox that stopped answering would hang the process
        # that is supposed to notice that.
        {build, progress} =
          Hosting.environment_sandbox_build_reading(environment_id, sandbox_state) ||
            {nil, nil}

        send(parent, {:read_result, self(), {sandbox_state, build, progress}})
      end)

    overdue_in = Cadence.interval_ms(state.sandbox_state || :unknown) + Cadence.grace_ms()

    %{
      state
      | reading: {pid, ref},
        overdue_timer: Process.send_after(self(), {:overdue, ref}, overdue_in)
    }
  end

  defp record(state, {sandbox_state, build, progress}) do
    checked_at = DateTime.utc_now()

    # A build that starts failing is news even though the sandbox is still
    # exactly as running as it was: `studio/FR-008/S2` is a disclosure about
    # the application, and a surface that only heard about the container would
    # keep presenting the last working output as current.
    news? =
      sandbox_state != state.sandbox_state or build != state.build or
        progress != state.progress or state.overdue?

    # ⚠️ Read here, once per transition, and never by a viewer: this process
    # exists to replace per-viewer reads, and a per-viewer address read would
    # bring that traffic back under another field's name.
    address =
      if news?,
        do: Hosting.environment_sandbox_address(state.environment.id, sandbox_state),
        else: state.address

    hostname = if news?, do: hostname(state.environment.id), else: state.hostname

    state = %{
      state
      | sandbox_state: sandbox_state,
        checked_at: checked_at,
        address: address,
        hostname: hostname,
        build: build,
        progress: progress,
        overdue?: false
    }

    if news? do
      # A read that merely confirms the state is not news, and saying so anyway
      # is the whole defect: it writes a live region, which a screen reader
      # announces, on a cadence with nothing behind it.
      broadcast(
        state,
        {:sandbox_state, state.environment.id,
         %{
           state: sandbox_state,
           checked_at: checked_at,
           address: address,
           hostname: hostname,
           build: build,
           progress: progress
         }}
      )

      Telemetry.preview_status_checked(
        state.tenant_id,
        state.environment,
        sandbox_state,
        checked_at
      )
    end

    state
  end

  defp landed(state) do
    Telemetry.preview_read(state.tenant_id, state.environment, state.sandbox_state)
    state
  end

  # `:absent` is the one state that cannot go stale by itself: an environment
  # with no sandbox cannot acquire one except through an act of the platform,
  # and every such act calls `invalidate/1`. So it is not re-read at all rather
  # than re-read on the long interval -- the reasoning
  # the product's preview panel recorded for its own cache,
  # applied where one copy serves every viewer.
  defp schedule_next(%{sandbox_state: :absent} = state), do: state

  defp schedule_next(state),
    do: %{state | timer: Process.send_after(self(), :tick, interval_ms(state))}

  defp interval_ms(%{progress: %{}}), do: Cadence.transitional_ms()
  defp interval_ms(state), do: Cadence.interval_ms(state.sandbox_state)

  defp cancel_timer(%{timer: nil} = state), do: state

  defp cancel_timer(state) do
    Process.cancel_timer(state.timer)
    %{state | timer: nil}
  end

  defp cancel_overdue(%{overdue_timer: nil} = state), do: state

  defp cancel_overdue(state) do
    Process.cancel_timer(state.overdue_timer)
    %{state | overdue_timer: nil}
  end

  defp broadcast(state, message) do
    Phoenix.PubSub.broadcast(Lagrange.Platform.Config.pubsub(), state.topic, message)
  end

  # -- Subscribers ----------------------------------------------------------

  defp track(state, subscriber) do
    already? = subscriber in Map.values(state.subscribers)

    if already? do
      state
    else
      ref = Process.monitor(subscriber)
      %{state | subscribers: Map.put(state.subscribers, ref, subscriber)}
    end
  end

  defp drop(state, subscriber) do
    case Enum.find(state.subscribers, fn {_ref, pid} -> pid == subscriber end) do
      nil ->
        state

      {ref, _pid} ->
        Process.demonitor(ref, [:flush])
        %{state | subscribers: Map.delete(state.subscribers, ref)}
    end
  end

  defp stop_when_unwatched(state) do
    if map_size(state.subscribers) == 0 do
      {:stop, :normal, state}
    else
      {:noreply, state}
    end
  end

  defp hostname(environment_id) do
    case Lagrange.Hosting.Routing.Address.for_environment(environment_id) do
      {:ok, hostname} -> hostname
      {:error, _no_address} -> nil
    end
  end

  defp publish_shape(state) do
    %{
      environment_id: state.environment.id,
      sandbox_state: state.sandbox_state,
      mechanism: state.mechanism,
      checked_at: state.checked_at,
      address: state.address,
      hostname: state.hostname,
      build: state.build,
      progress: state.progress,
      overdue?: state.overdue?,
      watcher: self()
    }
  end
end
