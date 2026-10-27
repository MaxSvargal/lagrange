defmodule Lagrange.Engine.Runtime do
  @moduledoc """
  The registry a run's in-flight model invocation registers itself in.

  Functions over one `Registry`, named `Lagrange.Engine.Runtime` and started by
  the product's `Application` with `keys: :unique`. A stage runs as a task under
  `Lagrange.Engine.RoleSupervisor`; nothing here starts or addresses an agent.
  The registry is named after the module so its child id is the module and a
  test can restart it.

  ## The entry

  Keyed `{:invocation, run_id}`, registered **by the process doing the work**, so
  it vanishes with that process and cannot outlive what it points at.
  `Lagrange.Engine.Teardown.reap_invocation/1` looks it up to stop billing.

  Its value holds `last_output_at` on `Lagrange.Engine.Clock.monotonic_time(:millisecond)`,
  moved forward on every stream event (`note_output/1`): the evidence of
  progress a silence check judges by. Monotonic, because wall-clock time can go
  backwards; in the registry, because a row would be a write per token.

  ## A stop is published per run

  The registry is per node, and a pause or cancel can arrive elsewhere.
  `stop/1` publishes on `stop_topic/1` on the engine's PubSub; each model call's
  `Lagrange.Engine.Runtime.Watcher` interrupts the turn and kills the invoking
  process if it is still alive after `stop_grace_ms/0`.

  A run's durable state is `Lagrange.Engine.Run`; a parked run holds no
  process, and resumption starts a fresh one from the row.
  """
  require Logger

  @doc """
  Registers the CALLING process as `run_id`'s in-flight invocation.

  ⚠️ Call this from the process doing the work: a registration made on another
  process's behalf outlives it and claims a dead run is still spending.

  Answers `:ok` either way. A run already holding an entry is a defect worth a
  log line, not worth failing the model call over.
  """
  @spec register_invocation(String.t()) :: :ok
  def register_invocation(run_id) when is_binary(run_id) do
    case Registry.register(__MODULE__, {:invocation, run_id}, %{
           last_output_at: Lagrange.Engine.Clock.monotonic_time(:millisecond)
         }) do
      {:ok, _owner} ->
        :ok

      {:error, {:already_registered, pid}} ->
        Logger.warning(
          "agents: run #{run_id} already has an invocation registered at #{inspect(pid)}; " <>
            "this one will not be reapable. The run's home lock should have refused it."
        )

        :ok
    end
  end

  @doc """
  Records that the CALLING process's invocation has just produced output.

  Only the registering process can move its stamp (`Registry.update_value/3`),
  so a bystander cannot claim life for a dead process. Answers `:ok` whether or
  not there is an entry.
  """
  @spec note_output(String.t()) :: :ok
  def note_output(run_id) when is_binary(run_id) do
    now = Lagrange.Engine.Clock.monotonic_time(:millisecond)

    _ =
      Registry.update_value(__MODULE__, {:invocation, run_id}, fn value ->
        Map.put(value, :last_output_at, now)
      end)

    :ok
  end

  @doc """
  When `run_id`'s invocation was last known to be alive, on
  `Lagrange.Engine.Clock.monotonic_time(:millisecond)`.

  `:none` means no invocation is registered, including when the process died. A
  caller waiting on silence must read it as "nothing is producing".
  """
  @spec last_output_at(String.t()) :: {:ok, integer()} | :none
  def last_output_at(run_id) when is_binary(run_id) do
    case Registry.lookup(__MODULE__, {:invocation, run_id}) do
      [{_pid, %{last_output_at: at}}] -> {:ok, at}
      _ -> :none
    end
  end

  @doc """
  Drops the calling process's invocation entry for `run_id`.

  Also done by the process dying. It exists so a long-lived worker is not
  reported as still invoking after its one invocation.
  """
  @spec unregister_invocation(String.t()) :: :ok
  def unregister_invocation(run_id) when is_binary(run_id) do
    Registry.unregister(__MODULE__, {:invocation, run_id})
  end

  @doc "The process running `run_id`'s invocation, if one is registered."
  @spec invocation(String.t()) :: {:ok, pid()} | :none
  def invocation(run_id) when is_binary(run_id) do
    case Registry.lookup(__MODULE__, {:invocation, run_id}) do
      [{pid, _value}] -> {:ok, pid}
      [] -> :none
    end
  end

  @doc """
  The PubSub topic a stop of `run_id` is published on.
  """
  @spec stop_topic(String.t()) :: String.t()
  def stop_topic(run_id) when is_binary(run_id), do: "agents:run_stop:" <> run_id

  @doc """
  Stops every invocation `run_id` has in flight, on every node.

  Publishes `{Lagrange.Engine.Runtime, :stop, run_id}` on `stop_topic/1`. Each
  invocation's `Lagrange.Engine.Runtime.Watcher` hears it, interrupts the turn
  and ends the invoking process if it is still alive after `stop_grace_ms/0`.
  Answers at once: the stop is delivered, not awaited.

  ⚠️ Call it after the state change that stops the run has committed. A model
  call reads the run's state after its watcher subscribed, so a stop committed
  before that read is seen by the read, and one committed after it reaches the
  watcher.
  """
  @spec stop(String.t()) :: :ok
  def stop(run_id) when is_binary(run_id) do
    Phoenix.PubSub.broadcast(
      Lagrange.Engine.Config.pubsub(),
      stop_topic(run_id),
      {__MODULE__, :stop, run_id}
    )
  end

  @doc """
  How long a watcher lets a stopped invocation end on its own before it kills
  the invoking process.

  From `config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms:`, 20 000 by default.
  """
  @spec stop_grace_ms() :: pos_integer()
  def stop_grace_ms do
    :lagrange_engine |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(:stop_grace_ms, 20_000)
  end

  @doc """
  Raises unless `stop_grace_ms/0` is above the driver's own escalation,
  `interrupt_grace_ms + exit_grace_ms`. `Lagrange.Platform.Application.boot!/0` calls it.

  ⚠️ A watcher that kills before the driver has closed and waited out its
  child ends the turn with no `result`, so a stop that could have been metered
  becomes an accounting gap.
  """
  @spec verify_stop_grace!() :: :ok
  def verify_stop_grace! do
    escalation = Lagrange.Engine.Harness.escalation_ms()

    if stop_grace_ms() > escalation do
      :ok
    else
      raise ArgumentError,
            "config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: #{stop_grace_ms()} must be " <>
              "above interrupt_grace_ms + exit_grace_ms (#{escalation}), or a stopped turn is " <>
              "killed before the harness can answer it"
    end
  end
end
