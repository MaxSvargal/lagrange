defmodule LagrangeWeb.Auth.SignInClosureTest do
  @moduledoc "A refused organization unbinds the session and shows why (`accounts/FR-060`)."
  # protects: a session still bound to an organization its product closed, and a refusal shown without the product's words
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    {member, _} = Generators.Accounts.confirmed_user()
    {stranger, _} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(member, tenant)
    Generators.Accounts.membership(stranger, other)

    %{tenant: tenant, member: member, stranger: stranger}
  end

  defp session(user, tenant_id) do
    build_conn()
    |> Plug.Test.init_test_session(%{"tenant_id" => tenant_id})
    |> Plug.Conn.assign(:current_user, user)
  end

  # A request to an organization-scoped page, through the plug that guards them.
  defp next_request(user, tenant_id), do: BindOrganization.call(session(user, tenant_id), [])

  # `POST /organizations/:tenant_id` through the product router.
  defp bind(user, tenant_id) do
    build_conn(:post, "/organizations/#{tenant_id}")
    |> Plug.Test.init_test_session(%{})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))
  end

  @tag scenario: "accounts/FR-060/S3"
  test "closing ends a bound session", ctx do
    assert %{halted: false} = next_request(ctx.member, ctx.tenant.id)

    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})
    conn = next_request(ctx.member, ctx.tenant.id)

    assert conn.halted
    assert redirected_to(conn) == "/organizations"
    assert Plug.Conn.get_session(conn, "tenant_id") == nil
    assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Closed for maintenance"
  end

  @tag scenario: "accounts/FR-060/S1"
  test "a closed organization shows its message to a member who binds", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})
    conn = bind(ctx.member, ctx.tenant.id)

    assert conn.status == 403
    assert conn.resp_body =~ "Closed for maintenance"
    assert Plug.Conn.get_session(conn, "tenant_id") == nil
  end

  @tag scenario: "accounts/FR-060/S2"
  test "an aged password is offered a new one before the binding completes", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:user, ctx.member.id, :change_password})
    conn = bind(ctx.member, ctx.tenant.id)

    assert conn.status == 403

    assert Plug.Conn.get_resp_header(conn, "x-lagrange-binding-error") == [
             "password_change_required"
           ]

    assert Plug.Conn.get_session(conn, "tenant_id") == nil

    conn = next_request(ctx.member, ctx.tenant.id)
    assert redirected_to(conn) == "/organizations"
    assert Plug.Conn.get_session(conn, "tenant_id") == nil
  end

  test "a person of another organization gets the platform's refusal, not the product's", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})

    conn = next_request(ctx.stranger, ctx.tenant.id)
    assert conn.status == 403
    refute conn.resp_body =~ "Closed for maintenance"

    conn = bind(ctx.stranger, ctx.tenant.id)
    assert conn.status == 403
    refute conn.resp_body =~ "Closed for maintenance"
    assert Authority.admit_calls(ctx.stranger) == []
  end
end
