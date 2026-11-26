defmodule Lagrange.Engine.Events do
  @moduledoc """
  Live fan-out for run events, over the engine's PubSub (`Lagrange.Engine.Config.pubsub/0`).

  One topic per run, which names the run's tenant (`engine/FR-618`). History comes from `Lagrange.Engine.RunEvent`; this carries
  only what is happening now, so nothing here replays or persists.
  """
  @moduledoc tier: :public

  require Logger

  # The queue `transact/2` fills and drains. In the process dictionary because
  # the boundary it belongs to is a transaction, which is a property of a
  # process and of nothing else -- passing it through `Lagrange.Engine.Gates`,
  # `Lagrange.Engine.Transitions` and three `Ash.Changeset` hooks would thread a
  # value that every one of them ignores.
  @deferred {__MODULE__, :deferred}

  # The rollback reason, kept out of Ash's error wrapping. See `remember/1`.
  @reason {__MODULE__, :rollback_reason}

  @doc "The PubSub topic carrying one run's live events, under the run's tenant."
  @spec topic(Ash.UUID.t(), Ash.UUID.t()) :: String.t()
  def topic(tenant_id, run_id) when is_binary(tenant_id) and is_binary(run_id),
    do: "run:#{tenant_id}:#{run_id}"

  @doc """
  Subscribe the calling process to one run's live events.

  ⚠️ **It takes the run, not its id, and that is the authorization.** A topic
  authorizes nothing, so a bare uuid would receive any tenant's live events;
  history is policy-filtered on `Lagrange.Engine.RunEvent`.

  Reading an `%Run{}` goes through a policy comparing `tenant_id` to the
  scope. `authorize?: false` still bypasses it, but that is greppable on a
  request path where a bare uuid is not. `Lagrange.Engine.Port.Live` is the
  authorized door.

  Messages arrive as `{:run_event, data}`.
  """
  @spec subscribe(Lagrange.Engine.Run.t()) :: {:ok, String.t()} | {:error, term()}
  def subscribe(%Lagrange.Engine.Run{tenant_id: tenant_id, id: run_id}) do
    topic = topic(tenant_id, run_id)

    with :ok <- Phoenix.PubSub.subscribe(Lagrange.Engine.Config.pubsub(), topic), do: {:ok, topic}
  end

  @doc false
  @spec join(Ash.UUID.t(), String.t()) :: :ok | {:error, :not_this_tenants | term()}
  def join(tenant_id, topic) when is_binary(tenant_id) and is_binary(topic) do
    if tenant_id in String.split(topic, ":") do
      Phoenix.PubSub.subscribe(Lagrange.Engine.Config.pubsub(), topic)
    else
      {:error, :not_this_tenants}
    end
  end

  @doc "Stop the calling process receiving the run's live events behind `topic`."
  @spec unsubscribe(String.t()) :: :ok
  def unsubscribe(topic) when is_binary(topic),
    do: Phoenix.PubSub.unsubscribe(Lagrange.Engine.Config.pubsub(), topic)

  @doc """
  Runs `fun` in a transaction and announces its events **after the commit**.

  An `after_transaction` hook fires after the *action's* transaction, not an
  outer one: a product's gate answer decides a gate inside its own
  transaction, so a hook-published `:gate_decided` would reach subscribers while the
  gate row is uncommitted (a second tab redraws the answered question), or
  announce a decision a rollback then undid.

  The queue is keyed on a boundary this application owns, not on Ash
  notifications: `Ash.Notifier.notify/1` sends nothing while the data layer is
  in a transaction, and under `Ecto.Adapters.SQL.Sandbox` every test is, so a
  notifier fan-out would be dead in tests and live only in production.

  `Ash.transact/3` rather than a raw repo transaction, so Ash knows it
  started the transaction and does not report missed notifications.

  Rolls back and discards the queue on `{:error, _}`.
  """
  @spec transact(Ash.Resource.t() | [Ash.Resource.t()], (-> term())) ::
          {:ok, term()} | {:error, term()}
  def transact(resources, fun) when is_function(fun, 0) do
    # The outermost boundary owns the flush: it is the one whose commit the
    # announcement is waiting for.
    outermost? = is_nil(Process.get(@deferred))
    if outermost?, do: Process.put(@deferred, [])

    try do
      resources
      |> Ash.transact(fn -> remember(fun) end)
      |> conclude(outermost?)
    after
      if outermost? do
        Process.delete(@deferred)
        Process.delete(@reason)
      end
    end
  end

  # ⚠️ `Ash.transact/3` wraps an `{:error, _}` reason in an `Ash.Error.Unknown`,
  # and callers such as a product's gate answer match on the tuples.
  # The reason is kept beside the rollback and handed back unchanged.
  defp remember(fun) do
    case fun.() do
      {:error, reason} = error ->
        Process.put(@reason, reason)
        error

      other ->
        other
    end
  end

  defp conclude({:ok, _result} = ok, true), do: flush(ok)
  defp conclude({:ok, _result} = ok, false), do: ok

  defp conclude({:error, wrapped}, _outermost?) do
    case Process.delete(@reason) do
      nil -> {:error, wrapped}
      reason -> {:error, reason}
    end
  end

  # ⚠️ The queue is taken off the process before anything in it runs: a
  # callback that writes, publishes or opens its own `transact/2` is past the
  # commit and must not queue behind a boundary that has already closed.
  defp flush(result) do
    (Process.delete(@deferred) || [])
    |> Enum.reverse()
    |> Enum.each(&announce/1)

    result
  end

  defp announce({:after_commit, fun}), do: run_after_commit(fun)

  # Same judgement the emitting hook makes: the row is committed, so a broadcast
  # that fails costs the live stream and not the record.
  defp announce(event) do
    case do_publish(event) do
      {:ok, _sent} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "agents: run event #{event.id} (run #{event.run_id} seq #{event.seq}) " <>
            "committed but was not fanned out: #{inspect(reason)}"
        )
    end
  end

  @doc """
  Runs `fun` once the work around it has committed: the standard for a side
  record written after a state transition.

  Inside `transact/2`, at any depth, `fun` is queued beside the events and runs
  once the outermost boundary commits, in the order it was queued; a rollback
  discards it. Outside one it runs now: the caller is past its own commit.

  ⚠️ Never Ash `after_transaction` for this: it fires on a rollback, and fires
  early, at the action's own commit, inside an outer `transact/2` (see
  `Lagrange.Engine.Changes.CancelThreadRuns`). An `after_transaction` hook that
  calls this is fine: the boundary decides.

  `fun` never fails its caller: a raise or throw is logged.
  """
  @spec after_commit((-> term())) :: :ok
  def after_commit(fun) when is_function(fun, 0) do
    case Process.get(@deferred) do
      nil -> run_after_commit(fun)
      queued -> Process.put(@deferred, [{:after_commit, fun} | queued])
    end

    :ok
  end

  defp run_after_commit(fun) do
    _ = fun.()
    :ok
  rescue
    error ->
      Logger.warning("agents: an after-commit callback failed: " <> Exception.message(error))
  catch
    kind, reason ->
      Logger.warning("agents: an after-commit callback failed: #{inspect({kind, reason})}")
  end

  @doc false
  @spec publish(Lagrange.Engine.RunEvent.t()) :: {:ok, :sent | :deferred} | {:error, term()}
  def publish(%{run_id: _run_id, kind: _kind} = event) do
    case Process.get(@deferred) do
      nil ->
        do_publish(event)

      queued ->
        Process.put(@deferred, [event | queued])
        {:ok, :deferred}
    end
  end

  defp do_publish(%{run_id: run_id, kind: kind} = event) do
    Lagrange.Engine.Config.pubsub()
    |> Phoenix.PubSub.broadcast(
      topic(tenant_of(event), run_id),
      {:run_event,
       %{
         id: event.id,
         run_id: run_id,
         seq: event.seq,
         kind: kind,
         stage_id: event.stage_id,
         payload: event.payload,
         occurred_at: event.occurred_at
       }}
    )
    |> case do
      :ok -> {:ok, :sent}
      {:error, _reason} = error -> error
    end
  end

  defp tenant_of(%{tenant_id: tenant_id}) when is_binary(tenant_id), do: tenant_id

  defp tenant_of(%{run_id: run_id}),
    do: Ash.get!(Lagrange.Engine.Run, run_id, authorize?: false).tenant_id
end
