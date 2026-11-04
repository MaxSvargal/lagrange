defmodule Lagrange.Engine.Cancellation do
  @moduledoc """
  Stopping a run, and the four things that stop one.

  ## Idempotent by the transition, not by a guard

  A second cancellation of the same run is a no-op, not an error or a second
  teardown. Reading the state and returning early loses the race between two
  cancellers. So this **attempts the transition** and classifies the refusal:
  `:cancel` leaves only `:admitted`, `:running` and `:awaiting_input`, so
  exactly one of two concurrent cancellations does the teardown.

  A **completed** run refuses the same transition with a different answer,
  `{:error, {:run_not_cancellable, id, :completed}}`, rather than reporting a
  cancellation that could not happen.

  ## Four reasons a run stops, four causes

  | Trigger | Cause recorded | Who calls |
  |---|---|---|
  | a person in Studio | `:cancelled_by_user` | Studio |
  | the tenant left `active` | `:cancelled_tenant_inactive` | `Lagrange.Engine.Workers.RunReconcileWorker` |
  | the thread was deleted | `:cancelled_thread_deleted` | `Lagrange.Engine.Changes.CancelThreadRuns`, and the same sweep behind it |
  | the flow run that started it stopped | `:cancelled_with_parent` | `Lagrange.Engine.Run.Changes.CancelChildren` |

  Four members of a closed set, so a Studio view can tell *you stopped this*
  from *your account was suspended*.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Thread
  alias Lagrange.Engine.Transitions
  alias Lagrange.AshOpts

  @doc """
  Cancels one run.

  Returns `{:ok, run}` for a run this call cancelled **and** for one already
  cancelled. The teardown runs inside `:cancel`
  (`Lagrange.Engine.Changes.ReleaseHeldResources`); a sandbox that does not
  release is retried by hosting's release sweep.
  """
  @spec cancel(Run.t(), atom(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def cancel(%Run{} = run, cause, opts \\ []) do
    case Engine.cancel_run(run, cause, %{}, AshOpts.take_or_unauthorized(opts)) do
      {:ok, cancelled} ->
        {:ok, cancelled}

      {:error, reason} ->
        if Transitions.refused?(reason), do: settled(run, opts), else: {:error, reason}
    end
  end

  @doc """
  Cancels every run still live on `thread`.

  Best-effort per run and reported per run: one unreachable sandbox must not
  stop the others being cancelled.
  """
  @spec cancel_thread_runs(Thread.t() | String.t(), keyword()) :: {:ok, non_neg_integer()}
  def cancel_thread_runs(thread_or_id, opts \\ []) do
    thread_id = id(thread_or_id)

    cancel_each(
      [query: [filter: [thread_id: thread_id]]],
      :cancelled_thread_deleted,
      opts,
      "thread #{thread_id}"
    )
  end

  @doc """
  Cancels every live child of the flow run `parent_id` that was started
  with `parent: :cancel` (`agents/FR-468`), as the platform.
  """
  @spec cancel_child_runs(String.t()) :: {:ok, non_neg_integer()}
  def cancel_child_runs(parent_id) when is_binary(parent_id) do
    cancel_each(
      [query: [filter: [parent_run_id: parent_id, parent_policy: :cancel]]],
      :cancelled_with_parent,
      [authorize?: false],
      "parent run #{parent_id}"
    )
  end

  @doc """
  Cancels every live flow run of `pipeline`, as the platform: an operator
  taking a migrated process back to its workers (`agents/FR-464`).
  """
  @spec cancel_flow_runs(atom()) :: {:ok, non_neg_integer()}
  def cancel_flow_runs(pipeline) when is_atom(pipeline) do
    cancel_each(
      [query: [filter: [pipeline: pipeline, origin: :flow]]],
      :cancelled_by_user,
      [authorize?: false],
      "flow #{pipeline}"
    )
  end

  # --- internals -------------------------------------------------------------

  defp cancel_each(read_opts, cause, opts, subject) do
    case Engine.list_live_runs(read_opts ++ [authorize?: false]) do
      {:ok, runs} ->
        {:ok, Enum.count(runs, &cancelled?(&1, cause, opts, subject))}

      {:error, reason} ->
        Logger.warning("agents: could not list live runs for #{subject}: #{inspect(reason)}")
        {:ok, 0}
    end
  end

  defp cancelled?(run, cause, opts, subject) do
    case cancel(run, cause, opts) do
      {:ok, _run} ->
        true

      {:error, reason} ->
        # Left live, and found again by the reconciler's `:abandoned` sweep, rather
        # than one unreachable sandbox keeping every other run alive.
        Logger.warning(
          "agents: run #{run.id} on #{subject} could not be cancelled: #{inspect(reason)}"
        )

        false
    end
  end

  # The transition was refused; read the run back only to name which refusal.
  defp settled(run, opts) do
    case Ash.get(Run, run.id, AshOpts.take_or_unauthorized(opts)) do
      {:ok, %Run{state: :cancelled} = cancelled} -> {:ok, cancelled}
      {:ok, %Run{state: state}} -> {:error, {:run_not_cancellable, run.id, state}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp id(%Thread{id: id}), do: id
  defp id(id) when is_binary(id), do: id
end
