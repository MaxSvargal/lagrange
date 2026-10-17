defmodule Axonn.Engine.Workers.StartHeldBriefWorker do
  @moduledoc """
  Starts the oldest brief held in a conversation once its run has ended.

  A job, not the socket that held the brief: assigns lose the brief on reload,
  and two tabs would each start it. `Axonn.Engine.Teardown.queue_held_brief/2`
  enqueues this inside the terminal transition, so a job exists exactly when the
  ending committed.

  Uniqueness leaves `executing` out: the run this job admits can end before the
  job is marked complete, and that ending must queue the next held brief. Two
  jobs may run at once; the claim behind the product's `lifecycle
  start_held_brief` makes that safe.

  On `:stages`, the queue of the work it starts.
  """
  use Oban.Worker,
    queue: :stages,
    max_attempts: 3,
    unique: [
      period: :infinity,
      keys: [:thread_id],
      states: [:available, :scheduled, :retryable, :suspended]
    ]

  alias Axonn.Engine.Pipelines
  alias Axonn.Scope

  @doc """
  Asks for the oldest held brief of `thread_id` to be started.
  """
  @spec request(String.t(), String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def request(thread_id, tenant_id) when is_binary(thread_id) and is_binary(tenant_id) do
    %{"thread_id" => thread_id, "tenant_id" => tenant_id}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"thread_id" => thread_id, "tenant_id" => tenant_id}}) do
    # A tenant that is not active cannot start work; the brief stays
    # held, where the person can still read, edit or remove it.
    with {:ok, scope} <- Scope.for_tenant(tenant_id),
         {:ok, _outcome} <-
           Pipelines.call(
             Pipelines.lifecycle(),
             :start_held_brief,
             [thread_id, scope],
             {:ok, :none}
           ) do
      :ok
    else
      {:error, reason} -> {:error, reason}
    end
  end
end
