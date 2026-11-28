defmodule Lagrange.Hosting.Routing.Checks.OwnsEnvironment do
  @moduledoc """
  The scope's tenant owns the environment a registration or crawler file is
  being written against.

  The tenant comes from the action context via
  `Lagrange.Scope.Checks.scope_tenant/1`: `Lagrange.Scope` puts `:tenant_id` there,
  and a platform `User` actor carries none.

  On a create `tenant_id` is caller input, so this reads the environment's persisted
  owner and also requires the denormalised `tenant_id` agree with it; either check
  alone leaves a hole.
  """
  use Ash.Policy.SimpleCheck

  alias Lagrange.Hosting.Routing.Targets
  alias Lagrange.Scope.Checks

  @impl true
  def describe(_opts), do: "the scope's tenant owns the target environment"

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         environment_id when is_binary(environment_id) <-
           Ash.Changeset.get_attribute(changeset, :environment_id) do
      Checks.agrees?(
        Ash.Changeset.get_attribute(changeset, :tenant_id),
        Targets.owner_ref(environment_id),
        tenant_id
      )
    else
      _ -> false
    end
  end

  def match?(_actor, _context, _opts), do: false
end
