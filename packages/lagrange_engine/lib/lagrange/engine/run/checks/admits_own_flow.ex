defmodule Lagrange.Engine.Run.Checks.AdmitsOwnFlow do
  @moduledoc """
  `:admit_flow` writes the tenant the action is scoped to (`agents/FR-464`).
  A flow run has no thread to own, so the claimed `tenant_id` is the whole
  answer.
  """
  @moduledoc tier: :internal
  use Ash.Policy.SimpleCheck

  alias Lagrange.Scope.Checks

  @impl true
  def describe(_opts), do: "a flow run admitted in the scope's own tenant"

  @impl true
  def match?(
        _actor,
        %{changeset: %Ash.Changeset{action: %{name: :admit_flow}} = changeset},
        _opts
      ) do
    with {:ok, tenant_id} <- Checks.scope_tenant(changeset),
         claimed when not is_nil(claimed) <- Ash.Changeset.get_attribute(changeset, :tenant_id) do
      to_string(claimed) == to_string(tenant_id)
    else
      _ -> false
    end
  end

  def match?(_actor, _context, _opts), do: false
end
