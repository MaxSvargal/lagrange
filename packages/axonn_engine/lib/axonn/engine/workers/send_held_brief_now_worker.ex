defmodule Axonn.Engine.Workers.SendHeldBriefNowWorker do
  @moduledoc """
  Sends a held brief into the working run now (`studio/FR-363`).

  A job, not the tab that pressed the control: the tab's process may end
  between the claim and the delivery, and the brief would be left `pending`
  with no run and no directive. Unique on the message while the job is
  unfinished, so a second press or a second tab sends once.

  The run's id travels as `target_run_id`, not `run_id`, so a run's park or end
  does not cancel the job that would put the brief back.

  On `:stages`, the queue of the work it starts.
  """
  use Oban.Worker,
    queue: :stages,
    max_attempts: 5,
    unique: [
      period: :infinity,
      keys: [:message_id],
      states: [:available, :scheduled, :retryable, :executing]
    ]

  import Ecto.Query, only: [from: 2]

  alias Axonn.Engine.Pipelines
  alias Axonn.Scope

  @live ["available", "scheduled", "retryable", "executing"]

  @type request :: %{
          required(:thread_id) => String.t(),
          required(:tenant_id) => String.t(),
          required(:message_id) => String.t(),
          required(:run_id) => String.t(),
          optional(:addressed_variant_id) => String.t() | nil
        }

  @doc """
  Asks for the held brief `message_id` to be sent into `run_id` now.
  """
  @spec request(request()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(%{thread_id: _, tenant_id: _, message_id: _, run_id: run_id} = request) do
    request
    |> Map.delete(:run_id)
    |> Map.put(:target_run_id, run_id)
    |> Map.put_new(:addressed_variant_id, nil)
    |> new()
    |> Oban.insert()
  end

  @doc """
  The ids of the briefs of `thread_id` whose send-now job has not finished.
  """
  @spec sending(String.t()) :: [String.t()]
  def sending(thread_id) when is_binary(thread_id) do
    workers = [inspect(__MODULE__), "Axonn.Agents.Workers.SendHeldBriefNowWorker"]

    Axonn.Resource.repo().all(
      from(j in Oban.Job,
        where:
          j.worker in ^workers and j.state in @live and
            fragment("?->>'thread_id' = ?", j.args, ^thread_id),
        select: fragment("?->>'message_id'", j.args)
      )
    )
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    %{
      "thread_id" => thread_id,
      "tenant_id" => tenant_id,
      "message_id" => message_id,
      "target_run_id" => run_id
    } = args

    opts =
      case args["addressed_variant_id"] do
        nil -> []
        variant_id -> [addressed_variant_id: variant_id]
      end

    case Scope.for_tenant(tenant_id) do
      {:ok, scope} ->
        _outcome =
          Pipelines.call(
            Pipelines.lifecycle(),
            :send_held_brief_now,
            [scope, thread_id, message_id, run_id, opts],
            :ok
          )

        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end
