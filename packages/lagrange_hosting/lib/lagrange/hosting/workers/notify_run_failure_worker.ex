defmodule Lagrange.Hosting.Workers.NotifyRunFailureWorker do
  @moduledoc """
  Mails the people who asked to be told that a run failed.

  The mail is the one the product declares as `:run_failed`'s sender.

  The job carries the ids the mail names (run, project, tenant), handed in by
  whoever raised it, so this worker reads no run. Recipients are resolved when
  it runs, so a switch turned off in the meantime is honoured and no addresses
  sit in the job table. A job that carries only a run id is logged and
  discarded.

  No `unique`: the enqueue rides the terminal transition's transaction, which
  cannot commit twice. (`NotifyEnvironmentStoppedWorker` needs one because its
  transition is reachable from any state.)

  One attempt: a retry cannot know which recipients were already reached, and
  losing one mail is better than sending some twice.
  """
  @moduledoc tier: :public
  use Lagrange.Tenancy.Workers.TenantWorker,
    queue: :hosting_notifications,
    mode: :system,
    max_attempts: 1

  require Logger

  alias Lagrange.Accounts.Notification
  alias Lagrange.Hosting.Project
  alias Lagrange.Product.Declaration

  @doc """
  Asks for the failed run `run_id` of `project_id` in `tenant_id` to be
  notified about.

  Called from inside the terminal transition's transaction, so the job and the
  transition commit together.
  """
  @spec notify(%{
          run_id: Ash.UUID.t(),
          project_id: Ash.UUID.t(),
          tenant_id: Ash.UUID.t()
        }) :: {:ok, Oban.Job.t()} | {:error, term()}
  def notify(%{run_id: run_id, project_id: project_id, tenant_id: tenant_id}) do
    %{"run_id" => run_id, "project_id" => project_id, "tenant_id" => tenant_id}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"project_id" => _, "tenant_id" => _}} = job), do: super(job)

  def perform(%Oban.Job{args: args}) do
    Logger.warning(
      "run failure notification discarded: the job carries no project or tenant " <>
        "(#{inspect(Map.get(args, "run_id"))})"
    )

    {:cancel, :missing_facts}
  end

  @impl Lagrange.Tenancy.Workers.TenantWorker
  def perform_scoped(
        %Oban.Job{
          args: %{"run_id" => run_id, "project_id" => project_id, "tenant_id" => tenant_id}
        },
        _opts
      ) do
    facts = %{
      tenant_id: tenant_id,
      project_ref: project_id,
      project_name: project_name(project_id),
      run_ref: run_id
    }

    sender = Declaration.sender(:run_failed)

    tenant_id
    |> Notification.recipients(:run_failed, project_id)
    |> Enum.each(&sender.deliver(&1, facts))

    :ok
  end

  # `nil` rather than a raise: the mail falls back to the project's id, and a
  # deleted project is no reason to withhold it.
  defp project_name(project_ref) do
    case Ash.get(Project, project_ref, authorize?: false) do
      {:ok, %Project{name: name}} -> name
      _unavailable -> nil
    end
  end
end
