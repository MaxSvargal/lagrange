defmodule Lagrange.Engine.Runtime.Watcher do
  @moduledoc """
  Stands beside one model invocation and ends it when its run is stopped.

  `watch/2` starts a process under `Lagrange.Engine.RoleSupervisor` that
  subscribes to `Lagrange.Engine.Runtime.stop_topic/1` and monitors the invoking
  process. On `{Lagrange.Engine.Runtime, :stop, run_id}` it calls
  `Lagrange.Engine.Harness.interrupt/1` on the invoker, waits
  `Lagrange.Engine.Runtime.stop_grace_ms/0`, and kills the invoker if it is still
  alive. It exits when the invoker does, and `unwatch/1` ends it when the
  invocation returns.

  A process beside the invocation, because the driver knows nothing of runs: it
  understands the interrupt, and the watcher translates a run's stop into it. A
  driver that never reads its mailbox is still ended by the kill, which closes
  its port, and muontrap reaps the child.

  ⚠️ `watch/2` answers once subscribed, so a stop published before the
  caller's next read of the run's state is either read or heard.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Runtime
  alias Lagrange.Engine.Harness

  @subscribe_timeout_ms 5_000

  @doc """
  Starts a watcher for `run_id`'s invocation in `invoker`, subscribed before
  this returns.
  """
  @spec watch(String.t(), pid()) :: {:ok, pid()} | {:error, term()}
  def watch(run_id, invoker \\ self()) when is_binary(run_id) and is_pid(invoker) do
    caller = self()
    ref = make_ref()

    with {:ok, pid} <-
           Task.Supervisor.start_child(Lagrange.Engine.RoleSupervisor, fn ->
             run(run_id, invoker, caller, ref)
           end) do
      monitor = Process.monitor(pid)

      receive do
        {^ref, :subscribed} ->
          Process.demonitor(monitor, [:flush])
          {:ok, pid}

        {:DOWN, ^monitor, :process, ^pid, reason} ->
          {:error, {:watcher_down, reason}}
      after
        @subscribe_timeout_ms ->
          Process.demonitor(monitor, [:flush])
          Process.exit(pid, :kill)
          {:error, :watcher_not_subscribed}
      end
    end
  end

  @doc """
  Ends the watcher once its invocation has returned, drops any interrupt it
  already sent the calling process, and answers `:stopped` when the run's stop
  reached the invocation.

  ⚠️ Waits for the watcher's death, so no interrupt can arrive after the flush
  and reach the caller's next invocation.
  """
  @spec unwatch(pid() | nil) :: :ok | :stopped
  def unwatch(nil), do: if(stopped?(), do: :stopped, else: :ok)

  def unwatch(pid) when is_pid(pid) do
    monitor = Process.monitor(pid)
    Process.exit(pid, :kill)

    receive do
      {:DOWN, ^monitor, :process, ^pid, _reason} -> :ok
    end

    :ok = Harness.flush_interrupts()
    if stopped?(), do: :stopped, else: :ok
  end

  defp run(run_id, invoker, caller, ref) do
    :ok = Phoenix.PubSub.subscribe(Lagrange.Engine.Config.pubsub(), Runtime.stop_topic(run_id))
    monitor = Process.monitor(invoker)
    send(caller, {ref, :subscribed})

    receive do
      {Runtime, :stop, ^run_id} -> stop(invoker, monitor)
      {:DOWN, ^monitor, :process, ^invoker, _reason} -> :ok
    end
  end

  @doc """
  Interrupts `invoker`'s invocation and marks it stopped, so the `unwatch/1`
  or `stopped?/0` that follows it answers that the stop reached it.

  ⚠️ The mark goes first, so a turn that returns before it reads the
  interrupt is still known to have been stopped.
  """
  @spec interrupt(pid()) :: :ok
  def interrupt(invoker) when is_pid(invoker) do
    send(invoker, {__MODULE__, :stopped})
    Harness.interrupt(invoker)
  end

  @doc "Whether the calling process was marked stopped by `interrupt/1`; takes the mark."
  @spec stopped?() :: boolean()
  def stopped? do
    receive do
      {__MODULE__, :stopped} -> true
    after
      0 -> false
    end
  end

  defp stop(invoker, monitor) do
    :ok = interrupt(invoker)

    receive do
      {:DOWN, ^monitor, :process, ^invoker, _reason} -> :ok
    after
      Runtime.stop_grace_ms() ->
        Process.exit(invoker, :kill)
        :ok
    end
  end
end
