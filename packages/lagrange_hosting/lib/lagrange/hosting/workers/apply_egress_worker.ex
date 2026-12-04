defmodule Lagrange.Hosting.Workers.ApplyEgressWorker do
  @moduledoc """
  Pushes one environment's allowlist to its running sandboxes after a grant
  or a revoke.

  The job carries the environment, not the list: the grants are read when it runs,
  so one pending job covers every change made before it starts. Uniqueness stops at
  `:executing`, so a change after a started job's read gets its own push.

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
