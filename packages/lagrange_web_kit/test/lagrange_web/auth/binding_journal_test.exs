defmodule LagrangeWeb.Auth.BindingJournalTest do
  @moduledoc "Each end of a binding is told through telemetry (`accounts/FR-063`)."
  # protects: accounts/FR-063 -- a product's journal missing how a bound session left its organization
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import Phoenix.ConnTest
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts.{BoundSession, BoundSessions, User}
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint
  @ended [:lagrange, :accounts, :binding, :ended]
  @established [:lagrange, :accounts, :binding, :established]

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)

    tenant = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    {member, password} = Generators.Accounts.confirmed_user()
    {stranger, _} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(member, tenant)
    Generators.Accounts.membership(member, other)
    Generators.Accounts.membership(stranger, other)

    parent = self()
    id = "binding-journal-#{inspect(make_ref())}"

    :telemetry.attach_many(
      id,
      [@ended, @established],
      fn
        @ended, _measurements, metadata, _ -> send(parent, {:ended, metadata})
        @established, _measurements, metadata, _ -> send(parent, {:established, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    %{tenant: tenant, other: other, member: member, password: password, stranger: stranger}
  end

  defp through_router(method, path, user, tenant_id) do
    build_conn(method, path)
    |> Plug.Test.init_test_session(%{"tenant_id" => tenant_id})
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))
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

  @tag scenario: "accounts/FR-063/S1"
  test "an idle end reaches the journal", ctx do
    Authority.sign_in(ctx.tenant.id, :idle_after, Duration.new!(minute: 15))

    {:ok, member} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => ctx.member.email,
        "password" => ctx.password
      })

    token = member.__metadata__.token
    through_router(:post, "/organizations/#{ctx.tenant.id}", member, nil)

    user_id = member.id
    tenant_id = ctx.tenant.id
    assert_receive {:established, %{user_id: ^user_id, tenant_id: ^tenant_id}}

    {:ok, jti} = BoundSessions.jti(token)

    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant_id))
    |> Ash.read_one!()
    |> Ash.Seed.update!(%{last_request_at: DateTime.add(DateTime.utc_now(), -16, :minute)})

    conn =
      build_conn()
      |> Plug.Test.init_test_session(%{"user_token" => token, "tenant_id" => tenant_id})
      |> Plug.Conn.assign(:current_user, member)
      |> BindOrganization.call([])

    assert conn.halted
    assert_receive {:ended, %{user_id: ^user_id, tenant_id: ^tenant_id, reason: :idle}}
  end
end
