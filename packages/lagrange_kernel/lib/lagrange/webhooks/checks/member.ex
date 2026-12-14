defmodule Lagrange.Webhooks.Checks.Member do
  @moduledoc "The actor is a member of the scope's tenant (`webhooks/FR-002`)."
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "actor is a member of the tenant"

  @impl true
  def match?(%{id: user_id} = actor, %{subject: %{context: %{tenant_id: tenant_id}}}, _opts)
      when is_binary(tenant_id) do
    case Lagrange.Accounts.membership_for(user_id, tenant_id, actor: actor) do
      {:ok, %{}} -> true
      _none -> false
    end
  end

  def match?(_actor, _context, _opts), do: false
end
