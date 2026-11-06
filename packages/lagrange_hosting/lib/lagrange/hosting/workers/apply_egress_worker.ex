defmodule Lagrange.Hosting.Workers.ApplyEgressWorker do
  @moduledoc """
  Pushes one environment's allowlist to its running sandboxes after a grant
  or a revoke.

  The job carries the environment, not the list: `Lagrange.Hosting.Egress.apply/1`
  reads the project's grants when the job runs, so a job enqueued by a
  grant and run after a later revoke pushes the list as it is now. That is
  also why a pending job absorbs the next enqueue: one waiting job per
  environment already covers every change made before it starts.

  Uniqueness stops at `:executing`. A job that has started may already
  have read the grants. Counting it (or a `:completed` one, Oban's default)
  as a duplicate would drop the push for a change made after that read: a
  revoke seconds after a grant would never reach the app.

  A mechanism without a live policy (`:egress_not_enforced`, Docker) is
  logged and the job ends: the grant is kept and applies at the next start.
  Any other failure is retried.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_egress,
    max_attempts: 5,
    unique: [keys: [:environment_id], period: 5, states: [:available, :scheduled, :retryable]]

  require Logger

  alias Lagrange.Hosting.Egress

  @doc "Asks for `environment_id`'s running sandboxes to be handed the current list."
  @spec enqueue(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(environment_id) do
    %{"environment_id" => to_string(environment_id)}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"environment_id" => environment_id}}) do
    case Lagrange.Hosting.get_environment(environment_id, authorize?: false) do
      {:ok, environment} -> apply_to(environment)
      {:error, _gone} -> :ok
    end
  end

  defp apply_to(environment) do
    case Egress.apply(environment) do
      :ok ->
        :ok

      {:error, :egress_not_enforced} ->
        Logger.info(
          "environment #{environment.id}: grants kept, not enforced live on #{environment.target_stack}"
        )

        :ok

      {:error, _reason} = error ->
        error
    end
  end
end
