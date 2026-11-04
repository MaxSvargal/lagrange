defmodule LagrangeWeb.Auth.BindingJournalTest do
  @moduledoc "Each end of a binding is told through telemetry (`accounts/FR-063`)."
  # protects: a product's journal missing how a bound session left its organization
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint
  @ended [:lagrange, :accounts, :binding, :ended]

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
    Generators.Accounts.membership(member, other)
    Generators.Accounts.membership(stranger, other)

    parent = self()
    id = "binding-journal-#{inspect(make_ref())}"

    :telemetry.attach(
      id,
      @ended,
      fn _event, _measurements, metadata, _ -> send(parent, {:ended, metadata}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    %{tenant: tenant, other: other, member: member, stranger: stranger}
  end

  defp through_router(method, path, user, tenant_id) do
    build_conn(method, path)
    |> Plug.Test.init_test_session(%{"tenant_id" => tenant_id})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.Router.call(LagrangeWeb.Test.Router.init([]))
  end

  defp next_request(user, tenant_id) do
    build_conn()
    |> Plug.Test.init_test_session(%{"tenant_id" => tenant_id})
    |> Plug.Conn.assign(:current_user, user)
    |> BindOrganization.call([])
  end

  test "a sign-out ends the binding", ctx do
    through_router(:delete, "/sign-out", ctx.member, ctx.tenant.id)

    user_id = ctx.member.id
    tenant_id = ctx.tenant.id
    assert_receive {:ended, %{user_id: ^user_id, tenant_id: ^tenant_id, reason: :sign_out}}
  end

  test "a switch ends the binding it leaves", ctx do
    through_router(:post, "/organizations/#{ctx.other.id}", ctx.member, ctx.tenant.id)

    user_id = ctx.member.id
    tenant_id = ctx.tenant.id
    assert_receive {:ended, %{user_id: ^user_id, tenant_id: ^tenant_id, reason: :switch}}
  end

  test "a product refusal ends the binding", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})
    next_request(ctx.member, ctx.tenant.id)

    user_id = ctx.member.id
    tenant_id = ctx.tenant.id

    assert_receive {:ended,
                    %{user_id: ^user_id, tenant_id: ^tenant_id, reason: :refused_by_product}}
  end

  test "a person of another organization ends no binding there", ctx do
    Authority.sign_in(ctx.tenant.id, :admit, {:refuse, "Closed for maintenance"})
    conn = next_request(ctx.stranger, ctx.tenant.id)

    assert conn.status == 403
    user_id = ctx.stranger.id
    refute_received {:ended, %{user_id: ^user_id}}
  end
end
