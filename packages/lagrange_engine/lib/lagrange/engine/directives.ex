defmodule Lagrange.Engine.Directives do
  @moduledoc """
  Delivering a person's sentence to a role, exactly once.

  `Lagrange.Engine.RunDirective` owns the writes and the definition of *pending*;
  this owns **exactly once**, which is a property of the step that reads the
  pending set and marks it delivered in the dispatch's transaction.

  ## `take_pending/2` is one step, and the lock makes it one

  Read-then-mark is two statements, and two boundaries running them at once
  deliver a sentence twice. The read takes `FOR UPDATE SKIP LOCKED`:

  * **`FOR UPDATE`** holds the rows to the end of the caller's transaction, so
    the mark and the dispatch commit or roll back together. A failed dispatch
    leaves the sentence pending, because nobody received it.
  * **`SKIP LOCKED`**: a second boundary is handed nothing and carries on,
    rather than blocking and then getting rows already delivered.

  ⚠️ **It must be called inside a transaction**, or the lock is released as it
  returns, so `take_pending/2` refuses rather than degrading. Open it with
  `Lagrange.Engine.Events.transact/2`, not a raw repo transaction.

  ## `abandon_pending/1` is the accounting, not a delivery

  A terminal run has no boundaries left. Its pending sentences are stamped
  `undelivered_at` rather than deleted: the person is owed the answer that
  nobody received it. Called from `Lagrange.Engine.Teardown`.
  """
  @moduledoc tier: :public

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunDirective

  @doc """
  Records a person's sentence against a run, addressed to `role`. It reaches
  the role at the run's next boundary; nothing stops a turn to deliver it.

  `message_id:` names the `Lagrange.Engine.Message` the sentence was sent as, so
  the delivery settles it.
  """
  @spec address(Ash.UUID.t(), atom(), String.t(), keyword()) ::
          {:ok, RunDirective.t()} | {:error, term()}
  def address(run_id, role, body, opts) do
    {message_id, opts} = Keyword.pop(opts, :message_id)

    Engine.address_run_directive(
      %{run_id: run_id, role: role, body: body, message_id: message_id},
      opts
    )
  end

  @doc """
  The pending directives for `run_id`, marked delivered in the caller's
  transaction.

  Returns them oldest first, the order the person said them in, or
  `{:error, :not_in_transaction}` with no surrounding transaction to hold the
  lock.
  """
  @spec take_pending(Ash.UUID.t(), keyword()) ::
          {:ok, [RunDirective.t()]} | {:error, term()}
  def take_pending(run_id, opts) do
    if Lagrange.Resource.repo().in_transaction?() do
      with {:ok, pending} <- locked_pending(run_id, opts) do
        mark_each(pending, opts)
      end
    else
      {:error, :not_in_transaction}
    end
  end

  @doc """
  Runs `fun` with this run's pending directives, in one transaction with the
  marks.

  `fun` receives the directives oldest first and returns `{:ok, term}` or
  `{:error, reason}`. An error rolls everything back, so an undelivered dispatch
  leaves its sentences pending. Returns what `fun` returned.

  ⚠️ **The only way a caller should take directives.** `take_pending/2` then
  dispatching outside the transaction marks delivered a sentence the role may
  never be handed.
  """
  @spec deliver(Ash.UUID.t(), keyword(), ([RunDirective.t()] -> {:ok, term()} | {:error, term()})) ::
          {:ok, term()} | {:error, term()}
  def deliver(run_id, opts, fun) when is_function(fun, 1) do
    result =
      Events.transact([RunDirective], fn ->
        with {:ok, directives} <- take_pending(run_id, opts) do
          fun.(directives)
        end
      end)

    # ⚠️ Unwrapped: `Ash.transact/3` returns `{:ok, <the function's result>}`,
    # and no call site should see `{:ok, {:ok, stage}}`. The error side is flat.
    case result do
      {:ok, {:ok, value}} -> {:ok, value}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Folds delivered directives into a stage's recorded `input`.

  Appends under `"directives"` rather than replacing: a stage continued twice
  has two sets of standing instructions. String keys, because `input` is a
  `:map` column and comes back with string keys.

  Each entry keeps the role the person addressed, so the prompt can say who a
  sentence was meant for.

  ⚠️ **Not filtered by role.** The pending set goes to the run's next boundary,
  whichever role it belongs to; filtering would strand a sentence addressed to
  a role that never runs again. The address is shown, not enforced.
  """
  @spec fold(map() | nil, [RunDirective.t()]) :: map()
  def fold(input, []), do: input || %{}

  def fold(input, directives) do
    input = input || %{}
    existing = Map.get(input, "directives", [])

    Map.put(
      input,
      "directives",
      existing ++
        Enum.map(directives, fn directive ->
          %{
            "id" => directive.id,
            "role" => to_string(directive.role),
            "body" => directive.body,
            "message_id" => directive.message_id
          }
        end)
    )
  end

  @doc """
  Stamps every still-pending directive of `run_id` as undelivered.

  Returns the directives it stamped. Takes no lock: a terminal run has no
  boundary left to race with.
  """
  @spec abandon_pending(Ash.UUID.t(), keyword()) ::
          {:ok, [RunDirective.t()]} | {:error, term()}
  def abandon_pending(run_id, opts) do
    with {:ok, pending} <- Engine.list_pending_directives(run_id, opts) do
      reduce_while(pending, &Engine.mark_directive_undelivered(&1, opts))
    end
  end

  @doc """
  Takes directive `id` back from its run, if no boundary took it first.

  The row is read pending under `FOR UPDATE`, so a boundary that holds it
  is waited for and then finds it gone, and one that comes after skips it.
  Exactly one of `withdrawn_at` and `delivered_at` is ever set.

  Returns `{:ok, :withdrawn}`, or `{:ok, :taken}` when a boundary or the
  run's end settled it first.
  """
  @spec withdraw(Ash.UUID.t(), keyword()) :: {:ok, :withdrawn | :taken} | {:error, term()}
  def withdraw(id, opts) do
    Events.transact([RunDirective], fn ->
      case locked(id, opts) do
        {:ok, [directive]} ->
          with {:ok, _withdrawn} <- Engine.withdraw_directive(directive, opts),
               do: {:ok, :withdrawn}

        {:ok, []} ->
          {:ok, :taken}

        {:error, reason} ->
          {:error, reason}
      end
    end)
    |> case do
      {:ok, {:ok, outcome}} -> {:ok, outcome}
      {:ok, {:error, reason}} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp locked(id, opts) do
    RunDirective
    |> Ash.Query.for_read(:read, %{}, opts)
    |> Ash.Query.filter(
      id == ^id and is_nil(delivered_at) and is_nil(undelivered_at) and is_nil(withdrawn_at)
    )
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read(opts)
  end

  defp locked_pending(run_id, opts) do
    RunDirective
    |> Ash.Query.for_read(:pending, %{run_id: run_id}, opts)
    |> Ash.Query.lock("FOR UPDATE SKIP LOCKED")
    |> Ash.read(opts)
  end

  defp mark_each(pending, opts) do
    reduce_while(pending, &Engine.mark_directive_delivered(&1, opts))
  end

  # ⚠️ One at a time, first failure stops the lot: a bulk update loses the
  # records it returns, and the caller must fold exactly the rows it marked.
  defp reduce_while(directives, fun) do
    Enum.reduce_while(directives, {:ok, []}, fn directive, {:ok, acc} ->
      case fun.(directive) do
        {:ok, stamped} -> {:cont, {:ok, [stamped | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, stamped} -> {:ok, Enum.reverse(stamped)}
      {:error, reason} -> {:error, reason}
    end
  end
end
