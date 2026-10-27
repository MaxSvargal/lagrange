defmodule Lagrange.Tenancy.Changes.QueueResumedJobs do
  @moduledoc """
  Queues `Lagrange.Tenancy.Workers.ResumeSuspendedJobs` inside `:resume`'s
  transaction, from the moment the suspension began (`tenancy/FR-019`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Tenancy.Workers.ResumeSuspendedJobs

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, tenant ->
      job = ResumeSuspendedJobs.job(tenant.id, changeset.data.state_changed_at)

      case Oban.insert(Lagrange.Platform.Config.oban(), job) do
        {:ok, _job} -> {:ok, tenant}
        {:error, reason} -> {:error, reason}
      end
    end)
  end
end
