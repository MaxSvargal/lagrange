defmodule Lagrange.Tenancy.Changes.HoldProvisionClaim do
  @moduledoc """
  Records that something is provisioning this row, and that it stopped, so
  stranded rows are decided from recorded state rather than elapsed time.

  The claim is written in the `INSERT` that claims the name and cleared
  `after_transaction` when the provisioning call returns, success or error, so
  a failed provision's row is reclaimable at once. `Lagrange.Tenancy.Stranded`
  reads its answers off this column.

  A crashed process runs no release hook, so the claim expires after
  `Lagrange.Tenancy.provision_claim_seconds/0`. Nothing refreshes it: a provision
  that outlives the expiry is reported as `:provision_claim_expired`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  @impl true
  def change(changeset, _opts, _context) do
    expires_at =
      DateTime.add(DateTime.utc_now(), Lagrange.Tenancy.provision_claim_seconds(), :second)

    changeset
    |> Ash.Changeset.force_change_attribute(:provision_claim_expires_at, expires_at)
    |> Ash.Changeset.after_transaction(fn changeset, result ->
      release(Ash.Changeset.get_attribute(changeset, :id))
      result
    end)
  end

  # A direct `UPDATE`: an update action would run name validation and lifecycle
  # telemetry on a row whose state does not move. A failure is logged and
  # swallowed: the claim expires on its own, and the organization was created.
  defp release(nil), do: :ok

  defp release(id) do
    case Ecto.Adapters.SQL.query(
           Lagrange.Resource.repo(),
           "UPDATE tenants SET provision_claim_expires_at = NULL WHERE id = $1",
           [Ecto.UUID.dump!(id)]
         ) do
      {:ok, _result} ->
        :ok

      {:error, error} ->
        Logger.warning(fn ->
          "could not release the provisioning claim on tenant #{id}: #{inspect(error)}"
        end)

        :ok
    end
  end
end
