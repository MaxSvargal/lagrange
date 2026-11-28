defmodule Lagrange.Hosting.Workers.InstallApplicationSecretsWorker do
  @moduledoc """
  Rewrites a project's application env file in every workspace it has,
  after a secret is stored or removed.

  The job carries the project, not the values: `Lagrange.Hosting.ApplicationEnv.refresh/1`
  resolves them when it runs, and no plaintext reaches `oban_jobs.args`.

  A rewrite that fails is retried here; one that never succeeds still left
  the secret stored, and the next generation writes the file anyway.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_reconcile,
    max_attempts: 5,
    unique: [keys: [:project_ref], states: [:available, :scheduled], period: :infinity]

  alias Lagrange.Hosting.ApplicationEnv

  @doc "Asks for `project_ref`'s workspaces to be rewritten."
  @spec enqueue(String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(project_ref) when is_binary(project_ref) do
    %{"project_ref" => project_ref}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"project_ref" => project_ref}}) do
    ApplicationEnv.refresh(project_ref)
  end
end
