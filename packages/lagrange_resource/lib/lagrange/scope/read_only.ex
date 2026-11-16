defmodule Lagrange.Scope.ReadOnly do
  @moduledoc """
  A create, update or destroy refused because its scope is read-only
  (`platform/FR-246`). It names the tenant and the state the scope was built
  for, so a product can tell its person why.
  """
  @moduledoc tier: :public

  use Splode.Error, fields: [:tenant_id, :state], class: :forbidden

  @impl true
  def message(%{tenant_id: tenant_id, state: state}),
    do: "tenant #{tenant_id} is #{state}: its scope is read-only"
end
