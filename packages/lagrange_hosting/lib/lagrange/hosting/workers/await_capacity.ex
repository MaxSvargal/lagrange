defmodule Lagrange.Hosting.Workers.AwaitCapacity do
  @moduledoc """
  Starts a sandbox that found no gateway with room, once one has room
  (`sandbox/FR-279/S2`). One job per sandbox; it snoozes while nothing fits,
  and a released placement or an admitted gateway wakes it early. A launch
  that answered wakes it at the end of its launch window,
  and a wait rechecks no later than that end. A sandbox that left
  `:starting` meanwhile was stopped or failed, and the job ends.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_cold_start,
    max_attempts: 1,
    unique: [
      keys: [:sandbox_id],
      period: :infinity,
      states: [:available, :scheduled, :executing, :retryable]
    ]

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Lifecycle

  @recheck_seconds 30

  @doc "Queues the wait for `sandbox_id`; a wait already queued is kept."
  @spec await(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def await(sandbox_id) do
    %{"sandbox_id" => sandbox_id}
    |> new(schedule_in: Placements.recheck_in(@recheck_seconds))
    |> Oban.insert()
  end

  @doc "Whether `sandbox_id`'s start is waiting for capacity."
  @spec waiting?(String.t()) :: boolean()
  def waiting?(sandbox_id) do
    sandbox_id = to_string(sandbox_id)

    Lagrange.Resource.repo().exists?(
      from(job in waits(), where: job.args["sandbox_id"] == ^sandbox_id)
    )
  end

  @doc "The sandboxes whose start is waiting for capacity."
  @spec waiting_ids() :: [String.t()]
  def waiting_ids,
    do: Lagrange.Resource.repo().all(from(job in waits(), select: job.args["sandbox_id"]))

  @doc "How many starts are waiting, and when the oldest of them began (`nil` for none)."
  @spec waits_since() :: {non_neg_integer(), DateTime.t() | nil}
  def waits_since do
    Lagrange.Resource.repo().one(
      from(job in waits(), select: {count(job.id), min(job.inserted_at)})
    )
  end

  @doc "Cancels the wait queued for `sandbox_id`, if any (`sandbox/FR-323`)."
  @spec cancel(String.t()) :: :ok
  def cancel(sandbox_id) do
    sandbox_id = to_string(sandbox_id)

    {:ok, _count} =
      Oban.cancel_all_jobs(from(job in waits(), where: job.args["sandbox_id"] == ^sandbox_id))

    :ok
  end

  @doc "Moves every snoozed wait forward to now, after room appeared."
  @spec wake() :: :ok
  def wake do
    {:ok, _count} = Oban.retry_all_jobs(from(job in waits(), where: job.state == "scheduled"))
    :ok
  end

  @doc """
  Moves every snoozed wait due after `at` forward to `at`, when a launch's
  slot frees then.
  """
  @spec wake_at(DateTime.t()) :: :ok
  def wake_at(%DateTime{} = at) do
    Lagrange.Resource.repo().update_all(
      from(job in waits(), where: job.state == "scheduled" and job.scheduled_at > ^at),
      set: [scheduled_at: at]
    )

    :ok
  end

  defp waits do
    worker = inspect(__MODULE__)

    from(job in Oban.Job,
      where:
        job.worker == ^worker and
          job.state in ["available", "scheduled", "executing", "retryable"]
    )
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_id" => sandbox_id}} = job) do
    case Ash.get(Lagrange.Hosting.SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{state: :starting} = record} ->
        Lagrange.Hosting.StartGate.run(job, :sandbox, fn -> attempt(record) end)

      _gone_or_moved_on ->
        :ok
    end
  end

  defp attempt(record) do
    if Placements.room_for?(record) or Placements.make_room(record) do
      started(record, Lifecycle.start_sandbox(record))
    else
      {:snooze, Placements.recheck_in(@recheck_seconds)}
    end
  end

  defp started(record, {:ok, %{state: :running}}) do
    Lagrange.Hosting.Routing.EdgePush.push(record.environment_ref)
    Lagrange.Hosting.StatusWatcher.invalidate(record.environment_ref)
    :ok
  end

  defp started(_record, {:ok, _still_waiting}),
    do: {:snooze, Placements.recheck_in(@recheck_seconds)}

  defp started(record, {:error, reason}) do
    Logger.warning("sandbox #{record.id}: the start after waiting failed: #{inspect(reason)}")
    :ok
  end
end
