defmodule Lagrange.Hosting.Lifecycle do
  @moduledoc """
  Stopping and starting a provisioned sandbox.

  ## The address is re-read from `start/1`, never reused

  The address **may differ** between runs: ports are commonly reassigned, a
  Unix socket path may carry a run identifier, a node name may be
  regenerated. The recorded address describes the *previous* run.

  So `mark_stopped` clears the address and `start_sandbox/2` writes back
  whatever `start/1` returned. The failure this prevents is quiet: reusing
  the recorded address leaves a sandbox that reports `running` with a
  plausible address, and every request to it goes nowhere.

  ## Storage survives; compute does not

  Stopping leaves stored data in place while compute is released. Neither
  this module nor the mechanism touches the sandbox's database on stop --
  that is `destroy_sandbox/2`'s job alone.

  ## Both directions are idempotent

  Stopping a stopped sandbox and starting a running one both succeed, so a
  caller retrying after a timeout is not punished for the retry.
  """

  require Logger

  alias Lagrange.Poll
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Beam.Reservation
  alias Lagrange.Hosting.Beam.WorkspaceReclaim
  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.Provision
  alias Lagrange.Hosting.Workers.NotifyEnvironmentStoppedWorker

  @doc """
  Stops a running sandbox, preserving its data store.

  Returns the updated registry record. Already-stopped is success. A stop with
  `reason: :idle` (the idle sweep's) and `reason: :evicted` (pressure eviction's)
  raise no stop notification (`sandbox/FR-293`).
  """
  @spec stop_sandbox(struct() | String.t(), keyword()) :: {:ok, struct()} | {:error, term()}
  def stop_sandbox(sandbox, opts \\ [])

  def stop_sandbox(sandbox_id, opts) when is_binary(sandbox_id) do
    with {:ok, record} <- fetch_record(sandbox_id), do: stop_sandbox(record, opts)
  end

  def stop_sandbox(record, opts) when is_struct(record) do
    # Read off the record before anything transitions: whether this is a stop
    # at all, and which stop it is. See `notify_stopped/3`.
    was_stopped? = record.state == :stopped
    began_at = record.state_changed_at

    run_transition(record, :stop, opts, fn ->
      with {:ok, mechanism} <- mechanism_for(record),
           {:ok, stopping} <- transition(record, :mark_stopping),
           :ok <- mechanism_stop(mechanism, stopping),
           :ok <- Placements.release(mechanism, record.id, record.memory_limit_mb),
           {:ok, stopped} <- transition(stopping, :mark_stopped) do
        unless Keyword.get(opts, :reason) in [:idle, :evicted],
          do: notify_stopped(stopped, was_stopped?, began_at)

        {:ok, stopped}
      end
    end)
  end

  @doc """
  Starts a stopped sandbox, re-registering whatever address it came back on.

  `application_start: {:queue, priority}` queues the sandbox's
  application start on `Lagrange.Hosting.Workers.StartApplication` instead of
  starting it inline (`sandbox/FR-285`); `{:queue, priority, wake}` also
  carries the wake it measures (`sandbox/FR-333`).

  Returns the updated registry record.
  """
  @spec start_sandbox(struct() | String.t(), keyword()) :: {:ok, struct()} | {:error, term()}
  def start_sandbox(sandbox, opts \\ [])

  def start_sandbox(sandbox_id, opts) when is_binary(sandbox_id) do
    with {:ok, record} <- fetch_record(sandbox_id), do: start_sandbox(record, opts)
  end

  def start_sandbox(record, opts) when is_struct(record) do
    run_transition(record, :start, opts, fn ->
      with {:ok, mechanism} <- mechanism_for(record),
           {:ok, starting} <- transition(record, :mark_starting),
           {:ok, started} <- mechanism_start(mechanism, starting),
           {:ok, started} <- await_if_waiting(started, starting),
           {:ok, running, _addressed} <-
             finish_start(mechanism, starting, started, opts) do
        # ⚠️ After the transition, result discarded: a sandbox woken by
        # the product's cold-start plug after the idle sweep stopped it must bring
        # its materialized application back, or its preview answers nothing.
        #
        # `ensure_started/1` is a no-op when nothing is built. Its probe goes
        # through `Lagrange.Hosting.execute_in_sandbox/3`, which reads `:running`
        # here and takes the no-op rung: not a second start.
        :ok = start_application(running, Keyword.get(opts, :application_start, :inline))
        {:ok, running}
      end
    end)
  end

  defp start_application(running, {:queue, priority}),
    do: start_application(running, {:queue, priority, nil})

  defp start_application(running, {:queue, priority, wake}) do
    with {:error, reason} <-
           Lagrange.Hosting.Workers.StartApplication.request(running.id, priority, wake) do
      Logger.warning(
        "sandbox #{running.id}: its application start was not queued: #{inspect(reason)}"
      )
    end

    :ok
  end

  defp start_application(running, _inline),
    do: Lagrange.Hosting.MaterializedApp.ensure_started(running)

  @doc """
  Records a sandbox the mechanism already runs as running, at the address the
  mechanism answers for it now.
  """
  @spec adopt_running(struct()) :: {:ok, struct()} | {:error, term()}
  def adopt_running(record) do
    sandbox = Lagrange.Hosting.Slots.sandbox(record)

    with {:ok, mechanism} <- mechanism_for(record),
         {:ok, addressed} <- resolve_address(mechanism, %{sandbox | context: %{}}) do
      mark_running(record, addressed)
    end
  end

  # Everything after the mechanism has started the sandbox, and the stop that
  # answers any of it failing.
  #
  # ⚠️ A sandbox that starts but fails after (no address, unreachable) is
  # stopped here, or the container runs with nothing tracking it. The stop is
  # best-effort; the ORIGINAL reason is what the caller and the record see.
  defp finish_start(mechanism, starting, started, opts) do
    with :ok <- await_reachable(mechanism, started, opts),
         {:ok, addressed} <- resolve_address(mechanism, started),
         {:ok, running} <- mark_running(starting, addressed) do
      {:ok, running, addressed}
    else
      {:error, _reason} = error ->
        release_started(mechanism, started, error)
        error
    end
  end

  defp release_started(mechanism, started, {:error, reason}) do
    Placements.release(mechanism, started.id, started.memory_limit_mb)

    case ExSandbox.stop(mechanism, started) do
      {:error, stop_reason} ->
        Logger.error(
          "sandbox #{started.id}: start failed (#{inspect(reason)}) and the stop that " <>
            "should release it also failed: #{inspect(stop_reason)}"
        )

      _stopped ->
        Logger.warning(
          "sandbox #{started.id}: start failed after the mechanism started it; " <>
            "stopped it: #{inspect(reason)}"
        )
    end
  rescue
    error ->
      Logger.error(
        "sandbox #{started.id}: start failed (#{inspect(reason)}) and stopping it " <>
          "raised: #{Exception.message(error)}"
      )
  end

  @default_reachability_timeout_ms 30_000
  @reachability_poll_ms 100
  @soft_limit_floor_mb 256

  @doc false
  # Wait for reachability with a **bounded** timeout, and report a
  # distinguishable failure when it is not reached.
  #
  # Not an Ash validation on `mark_running`: confirming reachability asks the
  # mechanism, which does not belong in the data layer. The resource enforces
  # a present address; this enforces that the address answers.
  #
  # `:timeout` ("it may yet come up") stays distinct from `:mechanism_error`
  # ("it will not"), and `Provision.classify/1` maps it into its own set.
  defp await_reachable(mechanism, sandbox, opts) do
    timeout_ms = Keyword.get(opts, :reachability_timeout_ms, @default_reachability_timeout_ms)

    fn -> reachable(mechanism, sandbox) end
    |> Poll.until(timeout_ms: timeout_ms, every_ms: @reachability_poll_ms)
    |> case do
      # Carries the last state observed, not just "timed out". An operator
      # reading `still :starting after 30000ms` knows the sandbox was coming
      # up and ran out of time; `:absent` says it never appeared at all.
      # Same timeout, materially different next step.
      {:timeout, state} -> {:error, {:timeout, %{after_ms: timeout_ms, last_status: state}}}
      answer -> answer
    end
  end

  defp reachable(mechanism, sandbox) do
    case ExSandbox.status(mechanism, sandbox) do
      {:ok, :running} ->
        {:halt, :ok}

      {:ok, state} ->
        {:cont, state}

      {:error, reason} ->
        # A mechanism that cannot answer is not the same as one that answered
        # "not yet". Reported immediately rather than polled against: retrying a
        # broken status call for the full timeout delays the failure without
        # changing it.
        {:halt, {:error, reason}}
    end
  end

  # ⚠️ Asked **after** `await_reachable/3`, never before: a published port is
  # bound at start, so an earlier read looks like a stopped sandbox.
  #
  # Asked only when `start/1` named no address (`ExSandbox.Mechanism.Docker`,
  # whose daemon reports the host port). `{:ok, nil}` is left for
  # `mark_running` to refuse, the one place deciding what a running sandbox
  # has.
  #
  # ⚠️ A per-port mechanism is asked for the SERVING slot's port first, and that
  # wins over `context`: slot `b` listens on P + 1, and a Beam relaunch can leave
  # `"peer:<id>"` in `context`.
  defp resolve_address(mechanism, started) do
    case serving_port(mechanism, started) do
      nil ->
        resolve_started_address(mechanism, started)

      port ->
        with_address(
          started,
          Links.address(started.id, ExSandbox.address(mechanism, started, port))
        )
    end
  end

  defp serving_port(mechanism, %ExSandbox.Sandbox{service_port: base, workspace_path: root})
       when is_integer(base) and is_binary(root) do
    Code.ensure_loaded(mechanism)

    if function_exported?(mechanism, :address, 2),
      do: Lagrange.Hosting.Slots.port(Lagrange.Hosting.Slots.serving(root), base)
  end

  defp serving_port(_mechanism, _started), do: nil

  defp with_address(started, {:ok, address}),
    do: {:ok, %{started | context: put_address(started.context, address)}}

  defp with_address(_started, {:error, _} = error), do: error

  defp resolve_started_address(mechanism, started) do
    case address_of(started) do
      nil ->
        with {:ok, address} <- Links.address(started.id, ExSandbox.address(mechanism, started)) do
          {:ok, %{started | context: put_address(started.context, address)}}
        end

      _already_answered ->
        {:ok, started}
    end
  end

  # The address written back is the one `start/1` just returned, read from the
  # mechanism's result rather than from `record.address`. `mark_stopped` cleared
  # the recorded value precisely so that a bug here surfaces as a validation
  # failure -- `mark_running` requires a present address -- instead of as a
  # stale address that looks correct.
  #
  # A running record ends its launch, so the capacity waits behind it wake at
  # its launch window's end.
  defp mark_running(record, started) do
    with {:ok, running} = ok <-
           Ash.update(
             record,
             %{address: address_of(started), mechanism_ref: started.mechanism_ref},
             action: :mark_running,
             authorize?: false
           ) do
      :ok = Placements.launched(running.id)
      ok
    end
  end

  # The address rides in `context`, not in a struct field. `ExSandbox.Sandbox`
  # has no `address` because an address is mechanism-shaped -- a port, a
  # socket path, a node name -- and giving it a typed field would be the
  # library assuming a shape. `context` is the opaque channel for exactly
  # this, and the host is the only party that interprets what comes back.
  defp address_of(%ExSandbox.Sandbox{context: context}), do: address_of(context)
  defp address_of(%{address: address}) when address not in [nil, ""], do: address
  defp address_of(_), do: nil

  defp mechanism_start(mechanism, record) do
    case Placements.place(
           mechanism,
           record
           |> Lagrange.Hosting.Slots.sandbox()
           |> memory_floor(record)
           |> memory_high(record)
           |> egress(record)
         ) do
      {:ok, sandbox} ->
        with {:error, _reason} = error <- launch(mechanism, sandbox) do
          Placements.release(mechanism, sandbox.id, sandbox.memory_limit_mb)
          error
        end

      {:error, :no_capacity} ->
        {:ok, :waiting}

      {:error, _reason} = error ->
        error
    end
  end

  @doc false
  @spec memory_floor(ExSandbox.Sandbox.t(), struct()) :: ExSandbox.Sandbox.t()
  def memory_floor(sandbox, record) do
    with mb when is_integer(mb) <-
           Lagrange.Config.get_env(:lagrange_hosting, :sandbox_memory_low_mb),
         {:ok, %{availability_mode: :always_running}} <-
           Ash.get(Lagrange.Hosting.Environment, record.environment_ref, authorize?: false) do
      %{sandbox | context: put_context(sandbox.context, :memory_low_mb, mb)}
    else
      _ -> sandbox
    end
  end

  # A stopped sandbox relaunches from what it is handed, so the allowlist a
  # provision composes is composed again here.
  defp egress(sandbox, record) do
    with {:ok, environment} <-
           Ash.get(Lagrange.Hosting.Environment, record.environment_ref, authorize?: false),
         {:ok, allowed} <-
           Lagrange.Hosting.Egress.parse(Lagrange.Hosting.Egress.allowed_for(environment)) do
      %{sandbox | context: put_context(sandbox.context, :network_allowlist, allowed)}
    else
      error ->
        Logger.warning("sandbox #{record.id}: starts without its allowlist: #{inspect(error)}")
        sandbox
    end
  end

  @doc """
  Sets the sandbox's soft memory limit to twice its environment's 95th
  percentile, between the floor and the configured share of its cap
  (`sandbox/FR-299`). With no readings or no configured share it is unchanged.
  """
  @spec memory_high(ExSandbox.Sandbox.t(), struct()) :: ExSandbox.Sandbox.t()
  def memory_high(%ExSandbox.Sandbox{memory_limit_mb: cap} = sandbox, record)
      when is_integer(cap) do
    with ratio when is_number(ratio) <-
           Keyword.get(Lagrange.Config.get_env(:ex_sandbox, :beam, []), :memory_high_ratio),
         {:ok, environment_id} <- Ecto.UUID.cast(record.environment_ref),
         p95 when is_integer(p95) <- Reservation.p95_bytes(environment_id) do
      bounds = %{floor_mb: @soft_limit_floor_mb, headroom: 1.0, allowance_mb: 0}
      mb = Reservation.amount_mb(p95, trunc(cap * ratio), bounds)
      %{sandbox | context: put_context(sandbox.context, :memory_high_mb, mb)}
    else
      _ -> sandbox
    end
  end

  def memory_high(sandbox, _record), do: sandbox

  defp put_context(context, key, value) when is_map(context) and not is_struct(context),
    do: Map.put(context, key, value)

  defp put_context(_context, key, value), do: %{key => value}

  defp await_if_waiting(:waiting, starting) do
    with :ok <- Placements.await(starting.id), do: {:waiting, starting}
  end

  defp await_if_waiting(started, _starting), do: {:ok, started}

  defp launch(mechanism, sandbox) do
    :ok = WorkspaceReclaim.before_launch(sandbox)

    case start_or_launch(mechanism, sandbox) do
      {:ok, %ExSandbox.Sandbox{} = started} ->
        {:ok, started}

      {:ok, %{address: _} = attrs} ->
        # The contract's typespec says `start/1` returns `%{address: ...}`, and
        # mechanisms that thread the struct through return the struct. Both are
        # accepted and normalised to the struct here, so one shape reaches the
        # rest of this module.
        #
        # `mechanism_ref` falls back to the recorded one: the ref identifies
        # the same sandbox across runs even though the address does not, so
        # a mechanism that does not restate it has not thereby dropped it.
        {:ok,
         %{
           sandbox
           | context: put_address(sandbox.context, Map.get(attrs, :address)),
             mechanism_ref: Map.get(attrs, :mechanism_ref) || sandbox.mechanism_ref
         }}

      {:ok, other} ->
        {:error, {:unexpected_start_result, other}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # A stopped sandbox placed on a gateway that never ran it is launched there
  # afresh: its workspace is shared, its own storage holds only caches.
  defp start_or_launch(mechanism, sandbox) do
    with {:error, _reason} = error <- ExSandbox.start(mechanism, sandbox) do
      case ExSandbox.status(mechanism, sandbox) do
        {:ok, :absent} ->
          with {:ok, provisioned} <- ExSandbox.provision(mechanism, sandbox),
               do: ExSandbox.start(mechanism, provisioned)

        _known ->
          error
      end
    end
  end

  # `context` is opaque and need not be a map -- a mechanism may put a tuple, a
  # pid, or nothing there. Only a map (or absence) can carry an address key, so
  # anything else is replaced rather than merged into: forcing a foreign context
  # into map shape would be the host interpreting a value it promised not to.
  defp put_address(context, address) when is_map(context) and not is_struct(context),
    do: Map.put(context, :address, address)

  defp put_address(_context, address), do: %{address: address}

  defp mechanism_stop(mechanism, record) do
    sandbox = Lagrange.Hosting.SandboxRecord.to_sandbox(record)

    case ExSandbox.stop(mechanism, sandbox) do
      :ok -> :ok
      {:ok, _} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  # The stack is read from the record rather than from the environment, because
  # a sandbox must stay operable by whichever mechanism provisioned it even if
  # its environment's `target_stack` has since been changed. Stopping a running
  # sandbox with a different mechanism than started it is how a sandbox becomes
  # unreclaimable.
  defp mechanism_for(%{mechanism: nil} = record),
    do: {:error, {:no_mechanism_recorded, record.id}}

  defp mechanism_for(%{mechanism: stack}), do: Lagrange.Hosting.Registry.fetch(stack)

  defp fetch_record(sandbox_id) do
    case Ash.get(Lagrange.Hosting.SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, record} -> {:ok, record}
      {:error, error} -> {:error, error}
    end
  end

  defp transition(record, action) do
    Ash.update(record, %{}, action: action, authorize?: false)
  end

  # One mail per stop, and notifying cannot fail the stop. It enqueues only
  # after `mark_stopped` succeeded, and only when the prior state was not
  # `:stopped` (a second stop is otherwise indistinguishable).
  #
  # ⚠️ Keyed on when the ended state began, not on `mark_stopped`'s write: Ash's
  # `now()` is per statement, so racing stops write different stamps that
  # `unique: [keys: [:sandbox_ref, :state_changed_at]]` would not collapse.
  #
  # Two racing stoppers hold the same record and share that key; two genuine
  # stops have a start, and its own `state_changed_at`, between them.
  defp notify_stopped(_stopped, true = _was_stopped?, _began_at), do: :ok

  defp notify_stopped(stopped, false = _was_stopped?, began_at) do
    case raise_notification(stopped, began_at) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "sandbox #{stopped.id} stopped but its notification could not be raised: " <>
            "#{inspect(reason)}"
        )

        :ok
    end
  end

  defp raise_notification(stopped, began_at) do
    case NotifyEnvironmentStoppedWorker.notify(stopped.id, began_at) do
      {:ok, _job} -> :ok
      {:error, reason} -> {:error, reason}
    end
  rescue
    exception -> {:error, exception}
  end

  # Every lifecycle path writes an operation record, failures included. On
  # failure the record is also moved to `failed` with a distinguishable cause
  # -- a sandbox left in `starting` or `stopping` forever is otherwise
  # indistinguishable from one that is merely slow.
  defp run_transition(record, action, opts, fun) do
    started_at = System.monotonic_time(:millisecond)
    result = fun.()
    duration_ms = System.monotonic_time(:millisecond) - started_at

    {result, opts} = waited(result, opts)
    result = settle(record, result)
    write_operation_record(record, action, result, duration_ms, opts)
    result
  end

  defp waited({:waiting, starting}, opts),
    do: {{:ok, starting}, Keyword.put(opts, :operation_detail, Placements.wait_detail())}

  defp waited(result, opts), do: {result, opts}

  defp settle(_record, {:ok, _} = ok), do: ok

  defp settle(record, {:error, reason}) do
    {cause, detail} = Provision.classify(reason)

    case Ash.update(record, %{reason: cause, detail: detail},
           action: :mark_failed,
           authorize?: false
         ) do
      {:ok, _} ->
        :ok

      {:error, error} ->
        Logger.error("failed to mark sandbox #{record.id} failed: #{inspect(error)}")
        :ok
    end

    {:error, reason}
  end

  defp write_operation_record(record, action, result, duration_ms, opts) do
    attribution = %{
      owner_ref: record.owner_ref,
      project_ref: Keyword.get(opts, :project_ref),
      environment_ref: record.environment_ref,
      sandbox_ref: record.id,
      duration_ms: duration_ms,
      occurred_at: DateTime.utc_now()
    }

    attribution =
      case result do
        # ⚠️ `failure_detail` on a *successful* operation: the only free-text
        # field, so a repair can name the status that provoked it. Every
        # other caller leaves it `nil`.
        {:ok, _} -> Map.put(attribution, :failure_detail, Keyword.get(opts, :operation_detail))
        {:error, _reason} -> attribution
      end

    OperationLog.record(action, attribution, result, &Provision.classify/1)
  end
end
