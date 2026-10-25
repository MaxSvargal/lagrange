defmodule Axonn.Tenancy.Changes.QueueResumedJobs do
  @moduledoc """
  Queues `Axonn.Tenancy.Workers.ResumeSuspendedJobs` inside `:resume`'s
  transaction, from the moment the suspension began (`tenancy/FR-019`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Axonn.Tenancy.Workers.ResumeSuspendedJobs

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, tenant ->
      job = ResumeSuspendedJobs.job(tenant.id, changeset.data.state_changed_at)

      case Oban.insert(Axonn.Platform.Config.oban(), job) do
        {:ok, _job} -> {:ok, tenant}
        {:error, reason} -> {:error, reason}
      end
    end)
  end
end
