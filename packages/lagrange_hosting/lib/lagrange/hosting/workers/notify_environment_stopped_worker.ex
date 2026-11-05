defmodule Lagrange.Hosting.Workers.NotifyEnvironmentStoppedWorker do
  @moduledoc """
  Mails the people who asked to be told that an environment stopped.

  One mail per stop, keyed on the sandbox and the `state_changed_at` it
  carried **before** the transition. Not the one `mark_stopped` wrote: that
  `now()` resolves per statement, so racing stoppers would carry two values.
  The pre-transition value is shared by racing stoppers, while two genuine
  stops differ because a start stands between them.

  A stop of an already-stopped sandbox is never enqueued:
  `Lagrange.Hosting.Lifecycle` checks the pre-transition state.

  The mail does not say why: a swept stop and a deliberate one look the same.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :hosting_notifications,
    # One attempt: a retry cannot know which recipients were already reached.
    max_attempts: 1,
    unique: [
      period: :infinity,
      keys: [:sandbox_ref, :state_changed_at],
      # `:incomplete` rather than a hand-written list, which would omit
      # `:suspended`; a suspended notification is still owed.
      states: :incomplete
    ]

  alias Lagrange.Accounts.Notification
  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Senders.SendEnvironmentStoppedEmail

  @doc """
  Asks for the stop of `sandbox_ref` to be notified about.

  `began_at` is the sandbox's `state_changed_at` as it stood **before** the
  stop. Both arguments form the uniqueness key, so callers ending the same
  state share one job.
  """
  @spec notify(String.t(), DateTime.t() | nil) :: {:ok, Oban.Job.t()} | {:error, term()}
  def notify(sandbox_ref, began_at) when is_binary(sandbox_ref) do
    %{"sandbox_ref" => sandbox_ref, "state_changed_at" => began_at}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"sandbox_ref" => sandbox_ref}}) do
    with {:ok, sandbox} <- fetch(SandboxRecord, sandbox_ref),
         {:ok, environment} <- fetch(Environment, sandbox.environment_ref) do
      notify_recipients(sandbox, environment)
    else
      {:error, reason} ->
        # The environment or its registry row is gone. `{:cancel, _}`: a row
        # that cannot be read now will not appear later.
        {:cancel, {:environment_not_found, sandbox_ref, reason}}
    end
  end

  defp notify_recipients(sandbox, environment) do
    facts = %{
      tenant_id: sandbox.owner_ref,
      project_ref: environment.project_id,
      project_name: project_name(environment.project_id),
      sandbox_ref: sandbox.id,
      environment_name: environment.name
    }

    sandbox.owner_ref
    |> Notification.recipients(:environment_stopped, environment.project_id)
    |> Enum.each(&SendEnvironmentStoppedEmail.deliver(&1, facts))

    :ok
  end

  defp fetch(resource, id) do
    case Ash.get(resource, id, authorize?: false) do
      {:ok, record} -> {:ok, record}
      {:error, reason} -> {:error, reason}
    end
  end

  # `nil` rather than a failure: the mail falls back to the project's id.
  defp project_name(project_ref) do
    case Ash.get(Project, project_ref, authorize?: false) do
      {:ok, %Project{name: name}} -> name
      _unavailable -> nil
    end
  end
end
