defmodule Lagrange.Accounts.Checks.ActorIsScopeMember do
  @moduledoc """
  The actor is a member of the tenant the scope names (`accounts/FR-039`).
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Accounts.Binding

  @impl true
  def describe(_opts), do: "actor is a member of the scope's tenant"

  @impl true
  def match?(actor, %{subject: %{context: %{tenant_id: tenant_id}}}, _opts),
    do: Binding.member?(actor, tenant_id)

  def match?(_actor, _context, _opts), do: false
end
