defmodule Axonn.Tenancy.Validations.IsStranded do
  @moduledoc """
  Refuses to discard a tenant that is not wreckage, on the action so no caller
  can skip it.

  The conditions (`:provisioning`, past grace, no live claim, no members) are
  evaluated by `Axonn.Tenancy.Stranded.obstruction/1` and only reported here.

  Ownership is enforced by the callers, not here:
  `Axonn.Accounts.OrganizationCreation` discards only rows the acting account
  created, and `Axonn.Tenancy.Workers.TenancyReconciler` is the platform sweep,
  which owns nothing. Other routes are closed by admin-only destroy policies.

  A missing actor is refused, since the actor travels on the lifecycle event.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Axonn.Tenancy.Stranded

  @impl true
  def validate(changeset, _opts, context) do
    if is_nil(context.actor) do
      # A cross-account destroy records who caused it. A property of the
      # request, not the row, so not one of `Stranded`'s conditions.
      {:error, field: :id, message: "requires an actor"}
    else
      wreckage(changeset.data)
    end
  end

  defp wreckage(tenant) do
    case Stranded.obstruction(tenant) do
      nil -> :ok
      {field, message} -> {:error, field: field, message: message}
    end
  end
end
