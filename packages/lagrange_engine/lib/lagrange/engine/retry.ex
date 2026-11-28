defmodule Lagrange.Engine.Retry do
  @moduledoc """
  Retries a run that stopped (`engine/FR-606`): a successor in the same
  thread, started at the stage the run stopped in, holding a finished copy of
  every stage the run finished, with their artifacts and the run's own, and
  the product's rows linked through the lifecycle's `on_fork/3`. The stopped
  run keeps its record.

  Only a `:failed` run that is still its thread's latest is retried, read
  under a row lock so two presses retry it once. Anything else is
  `{:error, {:not_retryable, run_id, why}}`.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.AshOpts
  alias Lagrange.Engine
  alias Lagrange.Engine.Admission
  alias Lagrange.Engine.Artifact
  alias Lagrange.Engine.Artifacts
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Gate
  alias Lagrange.Engine.Lifecycle
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.StageProducts
  alias Lagrange.Engine.Successor
  alias Lagrange.Engine.Workers.StageWorker

  @spec retry(String.t(), keyword()) :: {:ok, %{from: Run.t(), run: Run.t()}} | {:error, term()}
  def retry(run_id, opts) when is_binary(run_id) do
    Keyword.fetch!(opts, :scope)
    Events.transact([Run, Stage, Gate, Artifact], fn -> successor(run_id, opts) end)
  end

  defp successor(run_id, opts) do
    ash = AshOpts.take(opts)

    with {:ok, run} <- fetch_run(run_id, ash),
         :ok <- stopped(run),
         :ok <- latest(run, ash),
         {:ok, stages} <- Engine.list_stages_for_run(run.id, ash),
         {:ok, stopped_at} <- stopped_at(run, stages),
         {:ok, successor} <- Successor.admit(run, stopped_at.role, run.thread_id, opts),
         :ok <- Admission.occupy(successor, ash),
         {:ok, successor} <- Engine.start_run(successor, %{current_stage: stopped_at.role}, ash),
         :ok <- copy_stages(successor, finished(stages, stopped_at), ash),
         :ok <- copy_artifacts(successor, nil, run_artifacts(run, ash), ash),
         :ok <- on_fork(run, successor, opts),
         {:ok, _job} <-
           StageWorker.enqueue(successor, stopped_at.role, stopped_at.input || %{},
             pass: stopped_at.pass
           ) do
      %{from: run, run: successor}
    end
  end

  defp fetch_run(run_id, ash) do
    Run
    |> Ash.Query.filter(id == ^run_id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one(ash)
    |> case do
      {:ok, %Run{} = run} -> {:ok, run}
      {:ok, nil} -> {:error, {:run_not_found, run_id}}
      {:error, reason} -> {:error, {:run_not_found, run_id, reason}}
    end
  end

  defp stopped(%Run{state: :failed}), do: :ok
  defp stopped(%Run{} = run), do: refuse(run, {:not_stopped, run.state})

  defp latest(run, ash) do
    case Engine.latest_run_for_thread(run.thread_id, ash) do
      {:ok, %Run{id: id}} when id == run.id -> :ok
      {:ok, _later} -> refuse(run, :thread_moved_on)
      {:error, reason} -> {:error, {:thread_not_read, run.thread_id, reason}}
    end
  end

  defp stopped_at(run, stages) do
    role = run.failed_stage || run.current_stage

    case stages |> Enum.filter(&(&1.role == role)) |> List.last() do
      %Stage{} = stage -> {:ok, stage}
      nil -> refuse(run, :no_stopped_stage)
    end
  end

  defp finished(stages, stopped_at) do
    stages
    |> Enum.filter(
      &(&1.outcome == :ok and {&1.role, &1.pass} != {stopped_at.role, stopped_at.pass})
    )
    |> Enum.reverse()
    |> Enum.uniq_by(&{&1.role, &1.pass})
    |> Enum.reverse()
  end

  defp copy_stages(successor, stages, ash) do
    Enum.reduce_while(stages, :ok, fn source, :ok ->
      case copy_stage(successor, source, ash) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, {:stage_not_copied, source.id, reason}}}
      end
    end)
  end

  defp copy_stage(successor, source, ash) do
    with {:ok, stage} <-
           Engine.begin_stage(
             %{
               run_id: successor.id,
               role: source.role,
               pass: source.pass,
               attempt: 1,
               input: source.input
             },
             ash
           ),
         {:ok, finished} <-
           Engine.finish_reused_stage(
             stage,
             source.id,
             %{output: StageProducts.get(source, :output)},
             ash
           ),
         {:ok, artifacts} <- Engine.list_stage_artifacts(source.id, ash) do
      copy_artifacts(successor, finished.id, artifacts, ash)
    end
  end

  defp run_artifacts(run, ash) do
    case Engine.list_run_artifacts(run.id, ash) do
      {:ok, artifacts} -> Enum.filter(artifacts, &is_nil(&1.stage_id))
      {:error, _unread} -> []
    end
  end

  defp copy_artifacts(successor, stage_id, artifacts, ash) do
    Enum.reduce_while(artifacts, :ok, fn artifact, :ok ->
      attrs = %{
        run_id: successor.id,
        stage_id: stage_id,
        type: artifact.type,
        storage: artifact.storage,
        content: artifact.content,
        ref: artifact.ref,
        media_type: artifact.media_type,
        byte_size: artifact.byte_size,
        digest: artifact.digest,
        key: artifact.key,
        reused_from_id: artifact.id
      }

      case Engine.record_artifact(attrs, ash) do
        {:ok, copied} ->
          Artifacts.announce(copied)
          {:cont, :ok}

        {:error, reason} ->
          {:halt, {:error, {:artifact_not_copied, artifact.id, reason}}}
      end
    end)
  end

  defp on_fork(run, successor, opts) do
    case Lifecycle.on_fork(Pipelines.lifecycle(run), run.id, successor.id, opts) do
      :ok -> :ok
      {:error, reason} -> {:error, {:not_linked, run.id, reason}}
    end
  end

  defp refuse(run, why), do: {:error, {:not_retryable, run.id, why}}
end
