defmodule Lagrange.Hosting.Routing.Checks.OwnsEnvironment do
  @moduledoc """
  The scope's tenant owns the environment a registration or crawler file is
  being written against.

  The tenant comes from the action context via
  `Lagrange.Scope.Checks.scope_tenant/1`: `Lagrange.Scope` puts `:tenant_id` there,
  and a platform `User` actor carries none.

  `authorize_if(expr(tenant_id == ^context(:tenant_id)))` looks like it
  enforces this, but on a create it does not: `tenant_id` is caller input, so
  tenant A can attach a hostname to tenant B's environment by passing B's
  `tenant_id`, and the expression compares B to B and authorizes. That is a
  cross-tenant breach produced by a policy that reads as though it prevents
  one.

  So this reads the environment's actual owner, which is persisted and not
  caller-supplied, and also requires the denormalised `tenant_id` agree with
  it. Either check alone leaves a hole: the environment check alone lets a
  tenant write a wrong `tenant_id` onto its own registration, and the equality
  check alone is the hole above.

  A `SimpleCheck` rather than a `FilterCheck`, because it must load a related
  record to decide, which a filter over the resource under change cannot do.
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
      # Both halves -- see the moduledoc on why either alone is a hole.
      Checks.agrees?(
        Ash.Changeset.get_attribute(changeset, :tenant_id),
        Targets.owner_ref(environment_id),
        tenant_id
      )
    else
      _ -> false
    end
  end

  # No changeset means this is not a create; the read/update policies handle
  # those. Refusing here rather than passing keeps an unexpected context from
  # becoming an authorization.
  def match?(_actor, _context, _opts), do: false
end
