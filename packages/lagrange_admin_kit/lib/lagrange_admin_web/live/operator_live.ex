defmodule LagrangeAdminWeb.OperatorLive do
  @moduledoc """
  `/operators`: who can sign in to the admin, read-only. Operators are
  created and disabled by `Lagrange.Operators.Commands`; their permissions are
  changed on `/operators/permissions` (`operators/FR-012`). The list is
  cross-tenant, so reading it leaves no audit entry.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb.LiveResource

  backpex do
    resource Lagrange.Operators.Operator
    layout {LagrangeAdminWeb.AdminLayout, :admin}
    singular_name "Operator"
    plural_name "Operators"
    init_order %{by: :email, direction: :asc}

    fields do
      field :email
      field :disabled_at
      field :locked_until

      field :configures_agents? do
        module Backpex.Fields.Boolean
        label "Configures agents"
      end

      field :inserted_at
    end
  end
end
