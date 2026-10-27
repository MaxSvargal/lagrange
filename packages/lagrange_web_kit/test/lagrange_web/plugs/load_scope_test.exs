defmodule LagrangeWeb.Plugs.LoadScopeTest do
  @moduledoc """
  `LagrangeWeb.Plugs.LoadScope` -- a member is told their organization's state
  in the same sentence by the plug and by the sign-in and binding pages.
  """
  use ExUnit.Case, async: true

  # guards: platform/FR-049, the scope plug and the organization pages word a tenant state alike

  alias LagrangeWeb.Plugs.LoadScope

  @sentences %{
    tenant_provisioning: "This organization is still being prepared.",
    tenant_suspended: "This organization is suspended.",
    tenant_offboarding: "This organization is being removed."
  }

  @tag subject: "LagrangeWeb.Plugs.LoadScope/tenant-state-same-sentence-pages"
  test "each tenant state reads the same sentence on the plug and the pages" do
    for {state, sentence} <- @sentences do
      assert LoadScope.refusal_message(state) == sentence
      assert LagrangeWeb.OrganizationHTML.refusal_message(state) == sentence
    end
  end
end
