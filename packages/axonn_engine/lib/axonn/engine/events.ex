defmodule Axonn.Engine.Events do
  @moduledoc """
  Live fan-out for run events, over the engine's PubSub (`Axonn.Engine.Config.pubsub/0`).

  One topic per run. History comes from `Axonn.Engine.RunEvent`; this carries
  only what is happening now, so nothing here replays or persists.
  """

  require Logger

  # The queue `transact/2` fills and drains. In the process dictionary because
  # the boundary it belongs to is a transaction, which is a property of a
  # process and of nothing else -- passing it through `Axonn.Engine.Gates`,
  # `Axonn.Engine.Transitions` and three `Ash.Changeset` hooks would thread a
  # value that every one of them ignores.
  @deferred {__MODULE__, :deferred}

  # The rollback reason, kept out of Ash's error wrapping. See `remember/1`.
  @reason {__MODULE__, :rollback_reason}

  @doc "The PubSub topic carrying one run's live events."
  @spec topic(Ash.UUID.t()) :: String.t()
  def topic(run_id) when is_binary(run_id), do: "run:#{run_id}"

  @doc """
  Subscribe the calling process to one run's live events.

  ⚠️ **It takes the run, not its id, and that is the authorization.** A topic
  authorizes nothing, so a bare uuid would receive any tenant's live events;
  history is policy-filtered on `Axonn.Engine.RunEvent`.

  Reading an `%Run{}` goes through a policy comparing `tenant_id` to the
  scope. `authorize?: false` still bypasses it, but that is greppable on a
  request path where a bare uuid is not. `Axonn.Engine.Port.Live` is the
  authorized door.

  Messages arrive as `{:run_event, data}`.
  """
  @spec subscribe(Axonn.Engine.Run.t()) :: {:ok, String.t()} | {:error, term()}
  def subscribe(%Axonn.Engine.Run{id: run_id}) do
    topic = topic(run_id)

    with :ok <- Phoenix.PubSub.subscribe(Axonn.Engine.Config.pubsub(), topic), do: {:ok, topic}
  end

  @doc "Subscribe the calling process to a notification `topic` on the engine's PubSub."
  @spec join(String.t()) :: :ok | {:error, term()}
  def join(topic) when is_binary(topic),
    do: Phoenix.PubSub.subscribe(Axonn.Engine.Config.pubsub(), topic)

  @doc "Stop the calling process receiving the run's live events behind `topic`."
  @spec unsubscribe(String.t()) :: :ok
  def unsubscribe(topic) when is_binary(topic),
    do: Phoenix.PubSub.unsubscribe(Axonn.Engine.Config.pubsub(), topic)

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
  `Axonn.Engine.Changes.CancelThreadRuns`). An `after_transaction` hook that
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

  @doc """
  Broadcast one persisted event to its run's subscribers.

  Called only by `Axonn.Engine.Changes.EmitRunEvent`, after the row is
  committed. A failure is returned, not raised: the event is durable, and a
  subscriber that missed it re-reads history on its next connect.

  Inside `transact/2` the event is queued instead and goes out on commit,
  answering `{:ok, :deferred}`.
  """
  @spec publish(Axonn.Engine.RunEvent.t()) :: {:ok, :sent | :deferred} | {:error, term()}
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
    Axonn.Engine.Config.pubsub()
    |> Phoenix.PubSub.broadcast(
      topic(run_id),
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
end
