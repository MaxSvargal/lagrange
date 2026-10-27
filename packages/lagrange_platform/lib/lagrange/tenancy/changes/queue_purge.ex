defmodule Lagrange.Tenancy.Changes.QueuePurge do
  @moduledoc """
  Queues `Lagrange.Tenancy.Workers.PurgeTenant` inside `finalize_offboarding`'s
  transaction, so a refused finalize queues nothing (`tenancy/FR-015`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Tenancy.Workers.PurgeTenant

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, tenant ->
      case Oban.insert(PurgeTenant.job(tenant.id)) do
        {:ok, _job} -> {:ok, tenant}
        {:error, reason} -> {:error, reason}
      end
    end)
  end
end
