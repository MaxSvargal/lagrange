defmodule Axonn.Engine.Flow.Resume do
  @moduledoc """
  Gives every flow step a platform restart interrupted its next attempt
  (`agents/FR-461`, `sandbox/FR-115`). A step job counts as interrupted when
  it is `executing` and was attempted before this node booted. The step
  runs again with its attempt one past the dead one, so a body that cannot
  repeat itself reads `context.attempt` and fails.
  """

  import Ecto.Query

  require Logger

  alias Axonn.Engine.Flow.Runner
  alias Axonn.Engine.Workers.StageWorker

  @doc "Resumes the steps interrupted before `booted_at`, and answers how many."
  @spec interrupted(DateTime.t()) :: non_neg_integer()
  def interrupted(booted_at \\ node_booted_at()) do
    booted_at
    |> dead_jobs()
    |> Enum.count(&resume/1)
  end

  defp dead_jobs(booted_at) do
    worker = inspect(StageWorker)

    from(j in Oban.Job,
      where:
        j.state == "executing" and j.worker == ^worker and j.attempted_at < ^booted_at and
          fragment("(?->>'flow')::boolean", j.args)
    )
    |> then(&Oban.Repo.all(Oban.config(), &1))
  end

  defp resume(%Oban.Job{id: id, args: args}) do
    with :ok <- Oban.cancel_job(id),
         {:ok, step} <- step(args["role"]),
         {:ok, _job} <-
           Runner.enqueue(args["run_id"], step,
             attempt: (args["attempt"] || 1) + 1,
             item: args["item"]
           ) do
      Logger.warning("flow run #{args["run_id"]}: step #{step} resumed after a restart")
      true
    else
      error ->
        Logger.error("flow run #{args["run_id"]} could not be resumed: #{inspect(error)}")
        false
    end
  end

  defp step(role) when is_binary(role) do
    {:ok, String.to_existing_atom(role)}
  rescue
    ArgumentError -> {:error, {:unknown_step, role}}
  end

  defp step(role), do: {:error, {:unknown_step, role}}

  defp node_booted_at do
    {up_ms, _since_last} = :erlang.statistics(:wall_clock)
    DateTime.add(Axonn.Engine.Clock.now(), -up_ms, :millisecond)
  end
end
