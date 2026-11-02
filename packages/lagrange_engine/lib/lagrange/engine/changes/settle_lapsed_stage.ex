defmodule Lagrange.Engine.Changes.SettleLapsedStage do
  @moduledoc """
  What happens to a run whose stage lease lapsed: nobody
  renewed it, so no process runs the stage any more.

  - **Resumes left** (`stage_resumes < resume_allowance`): counts one resume,
    clears the lease and, in the same transaction, enqueues the start job for
    the run's unfinished stage under a new generation. The start job finds
    that stage row and resumes its session, and it never claims a
    slot: the run is `:running` and already holds one. A finished stage is
    never re-run; see `resume/1` for what is started instead.
  - **Allowance spent:** strands the run in the same transaction. The shared
    terminal tail gives the slot back.

  ⚠️ The lapse is in the update's own filter, so a lease renewed after the
  sweep's read refuses with `StaleRecord` instead of resuming a live stage.

  ⚠️ The writes are `atomic_update`s, not changed attributes. Ash writes no
  attribute equal to the loaded value, and the loaded run can be stale.

  ⚠️ The job is inserted in `after_action`, inside the transaction: a resume
  that lost its job would leave an open stage nobody runs or sweeps.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr
  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Workers.StageWorker

  @impl true
  def change(changeset, _opts, _context) do
    changeset =
      Ash.Changeset.filter(
        changeset,
        Ash.Expr.expr(not is_nil(stage_lease_holder) and stage_lease_expires_at < now())
      )

    resumes = changeset.data.stage_resumes

    # Both branches clear the lease, so both write, and the write is what
    # carries the filter: an update with nothing to write never reaches the
    # table, and its guard with it.
    changeset =
      changeset
      |> Ash.Changeset.atomic_update(:stage_lease_holder, nil)
      |> Ash.Changeset.atomic_update(:stage_lease_expires_at, nil)

    # A lapsed call's reservation is counted in full (`metering/FR-034/S3`):
    # what it spent before its process stopped is not known.
    changeset = Ash.Changeset.after_action(changeset, fn _changeset, run -> settle_held(run) end)

    if resumes < resume_allowance() do
      changeset
      |> Ash.Changeset.atomic_update(:stage_resumes, Ash.Expr.expr(stage_resumes + 1))
      |> Ash.Changeset.after_action(fn _changeset, run -> resume(run) end)
    else
      Ash.Changeset.after_action(changeset, fn _changeset, run -> strand(run) end)
    end
  end

  defp settle_held(run) do
    Stage
    |> Ash.Query.filter(run_id == ^run.id and reserved_usd > 0)
    |> Ash.read!(authorize?: false)
    |> Enum.reduce_while({:ok, run}, fn stage, {:ok, run} ->
      case Lagrange.Engine.Budget.settle(run, stage, stage.reserved_usd, stage.reserved_usd) do
        {:ok, run} -> {:cont, {:ok, run}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  @doc "How many times a lapsed stage is resumed before its run is stranded."
  @spec resume_allowance() :: non_neg_integer()
  def resume_allowance do
    :lagrange_engine
    |> Lagrange.Config.get_env(Lagrange.Engine.StageRunner, [])
    |> Keyword.get(:resume_allowance, 3)
  end

  # Which stage to start again, in order: an unfinished row for the current
  # role, on its own input and attempt; nothing, when a start job for that
  # role already waits (the handoff committed with it); the run's last
  # handoff to that role, when no row exists for its attempt (the job was
  # lost), on the input and attempt the handoff recorded.
  #
  # ⚠️ A finished row is never re-run. When none holds, only the lease is
  # cleared; the settlement and the stranding sweep own a finished stage.
  defp resume(run) do
    case resumable(run) do
      {:start, input, attempt, pass} -> start(run, input, attempt, pass)
      :nothing_to_start -> {:ok, run}
    end
  end

  defp resumable(run) do
    case unfinished_stage(run) do
      %Stage{input: input, attempt: attempt, pass: pass} ->
        {:start, input || %{}, attempt, pass}

      nil ->
        if StageWorker.queued?(run.id, run.current_stage),
          do: :nothing_to_start,
          else: lost_handoff(run)
    end
  end

  # ⚠️ With the row's pass: the planner's `:settle` stage resumed as its
  # first pass would open a second briefing.
  defp start(run, input, attempt, pass) do
    case StageWorker.enqueue(run, run.current_stage, input,
           attempt: attempt,
           pass: pass,
           generation: "l#{run.stage_resumes}",
           resume: true
         ) do
      {:ok, _job} -> {:ok, run}
      {:error, reason} -> {:error, reason}
    end
  end

  defp unfinished_stage(run) do
    Stage
    |> Ash.Query.filter(run_id == ^run.id and role == ^run.current_stage and is_nil(finished_at))
    |> Ash.Query.sort(attempt: :desc)
    |> Ash.Query.limit(1)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %Stage{} = stage} -> stage
      _none -> nil
    end
  end

  defp lost_handoff(run) do
    with {:ok, %{payload: payload}} <-
           Engine.latest_event_for_run_of_kind(run.id, :handoff,
             authorize?: false,
             not_found_error?: false
           ),
         true <- to_string(field(payload, :to)) == to_string(run.current_stage),
         attempt when is_integer(attempt) <- field(payload, :attempt),
         false <- stage_written?(run, attempt) do
      {:start, field(payload, :input) || %{}, attempt, nil}
    else
      _no_lost_handoff -> :nothing_to_start
    end
  end

  defp stage_written?(run, attempt) do
    Stage
    |> Ash.Query.filter(run_id == ^run.id and role == ^run.current_stage and attempt == ^attempt)
    |> Ash.exists?(authorize?: false)
  end

  # Read back from a `:map` column, the payload's keys are strings.
  defp field(payload, key), do: Map.get(payload, to_string(key), Map.get(payload, key))

  defp strand(run) do
    case Engine.strand_run(run, authorize?: false) do
      {:ok, stranded} -> {:ok, stranded}
      {:error, reason} -> {:error, reason}
    end
  end
end
