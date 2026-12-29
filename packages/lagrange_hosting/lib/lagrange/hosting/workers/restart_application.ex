defmodule Lagrange.Hosting.Workers.RestartApplication do
  @moduledoc """
  Starts again the application of a running sandbox that stopped answering,
  backing off 30 s, 2 min, 8 min, then every 30 min, and recording each
  attempt (`sandbox/FR-284`). A sandbox a repair or a publish holds, and an
  application younger than 15 minutes, are left for a later attempt. A
  sandbox a failed attempt settled `failed` is started no more, and the job
  waits to send the notice of its outage (`sandbox/FR-291`).
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_app_start,
    priority: 2,
    max_attempts: 1,
    unique: [keys: [:sandbox_id], period: :infinity, states: :incomplete]

  require Ash.Query

  alias Lagrange.Hosting.AdvisoryLock
  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.OperationLog
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.OutageNotice
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.SiteFacts

  @backoff_seconds [30, 120, 480, 1_800]
  @held_seconds 60
  @compile_grace_seconds 900
  @failed "application_failed"

  @spec request(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(sandbox_id) do
    %{"sandbox_id" => sandbox_id, "first_down_at" => DateTime.to_iso8601(DateTime.utc_now())}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_id" => sandbox_id} = args} = job) do
    {:ok, first_down_at, _offset} = DateTime.from_iso8601(args["first_down_at"])

    case Ash.get(SandboxRecord, sandbox_id, authorize?: false) do
      {:ok, %{state: :running} = record} ->
        Lagrange.Hosting.StartGate.run(job, :application, fn ->
          locked(record, first_down_at)
        end)

      {:ok, %{state: :failed, failure_reason: :application_failed} = record} ->
        settled(record, first_down_at)

      _stopped_or_gone ->
        :ok
    end
  end

  # `sandbox/FR-304` starts a settled application no more, and `sandbox/FR-291` still
  # owes the operators the notice of its outage.
  defp settled(record, first_down_at) do
    case OutageNotice.due_in(first_down_at) do
      0 ->
        cause = (record.failure_detail || "not recorded") |> String.split("\n") |> hd()
        OutageNotice.failed(record, first_down_at, cause)

      seconds ->
        {:snooze, seconds}
    end
  end

  defp locked(record, first_down_at) do
    case AdvisoryLock.try_with_sandbox(record.id, fn -> attempt(record, first_down_at) end) do
      {:error, :locked} -> {:snooze, @held_seconds}
      result -> result
    end
  end

  defp attempt(record, first_down_at) do
    if ApplicationLiveness.answers?(record) do
      OutageNotice.recovered(record)
    else
      began = System.monotonic_time(:millisecond)
      restart(record, MaterializedApp.probe(record), began, first_down_at)
    end
  end

  defp restart(record, {:ok, :nothing_built}, began, _first_down_at) do
    unless ApplicationLiveness.nothing_built?(record.id),
      do: write(record, began, {:ok, "nothing_to_start"})

    :ok
  end

  defp restart(_record, {:ok, {:running, age}}, _began, _first_down_at)
       when is_integer(age) and age < @compile_grace_seconds,
       do: {:snooze, @held_seconds}

  defp restart(record, {:ok, probe}, began, first_down_at) do
    case ApplicationLiveness.start_from(record, probe) do
      :ok ->
        write(record, began, {:ok, "application_start"})
        OutageNotice.recovered(record)

      {:error, reason} ->
        failed(record, reason, began, first_down_at)
    end
  end

  defp restart(record, {:error, reason}, began, first_down_at),
    do: failed(record, reason, began, first_down_at)

  defp failed(record, reason, began, first_down_at) do
    write(record, began, {:error, reason})
    {_reason, detail} = classify(reason)
    OutageNotice.failed(record, first_down_at, String.replace_prefix(detail, "#{@failed}: ", ""))
    {:snooze, backoff(failures_since(record, first_down_at))}
  end

  defp backoff(failures), do: Enum.at(@backoff_seconds, failures - 1, List.last(@backoff_seconds))

  defp failures_since(record, since) do
    pattern = @failed <> "%"

    OperationRecord
    |> Ash.Query.filter(
      sandbox_ref == ^record.id and action == :start and result == :failure and
        occurred_at >= ^since and like(failure_detail, ^pattern)
    )
    |> Ash.count!(authorize?: false)
  end

  defp write(record, began, outcome) do
    attribution = %{
      owner_ref: record.owner_ref,
      environment_ref: record.environment_ref,
      sandbox_ref: record.id,
      duration_ms: System.monotonic_time(:millisecond) - began,
      occurred_at: DateTime.utc_now()
    }

    case outcome do
      {:ok, detail} ->
        OperationLog.record(:start, Map.put(attribution, :failure_detail, detail), :ok, & &1)

      {:error, reason} ->
        OperationLog.record(:start, attribution, {:error, reason}, &classify/1)
    end

    SiteFacts.changed(record)
  end

  defp classify(:not_answering),
    do: {:application_failed, "#{@failed}: not answering after the start"}

  defp classify(:exited), do: {:application_failed, "#{@failed}: exited after the start"}
  defp classify(reason), do: {:mechanism_error, "#{@failed}: #{inspect(reason)}"}
end
