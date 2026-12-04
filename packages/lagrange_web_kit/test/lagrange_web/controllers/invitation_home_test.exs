defmodule LagrangeWeb.InvitationHomeTest.ProjectsHome do
  @moduledoc "A second product, whose home is `/projects`."
  use Lagrange.Product

  identity do
    name("Projects home")
    home("/projects")
    currency(:usd)
  end
end

defmodule LagrangeWeb.InvitationHomeTest do
  @moduledoc "An accepted invitation lands on the home the product declares (`accounts/FR-047`)."
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Organization
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.InvitationHomeTest.ProjectsHome

  @endpoint LagrangeWebKit.TestEndpoint

  defp through_router(method, path, user) do
    build_conn(method, path)
    |> Plug.Test.init_test_session(%{})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))
  end

  @tag scenario: "accounts/FR-047/S1"
  test "an invitation in a second product lands on its home" do
    with_config(:lagrange_kernel, product: ProjectsHome)

    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(owner, tenant)
    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: owner)

    address = "invitee-#{System.unique_integer([:positive])}@example.test"
    {invitee, _password} = Generators.Accounts.confirmed_user(email: address)

    assert {:ok, invitation} = Organization.invite_member(scope, address)
    assert {:error, :already_invited} = Organization.invite_member(scope, address)

    assert {:ok, _accepted} = Accounts.accept_invitation(invitation, actor: invitee)
    conn = through_router(:post, "/organizations/#{tenant.id}", invitee)

    assert redirected_to(conn) == "/projects"
    assert Plug.Conn.get_session(conn, "tenant_id") == tenant.id

    assert {:ok, members} = Organization.organization_members(scope)
    assert invitee.id in Enum.map(members, & &1.membership.user_id)
  end
end
