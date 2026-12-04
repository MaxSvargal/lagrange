defmodule LagrangeWeb.Auth.BindRefusalTest do
  @moduledoc "Binding to an organization is refused to a non-member by every path (`accounts/FR-050`)."
  # Sync: shared_sandbox -- the live page reads the database from its own process.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{Binding, BoundSessions, User}
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Plugs.BindOrganization

  @endpoint LagrangeWebKit.TestEndpoint

  setup do
    first = Generators.Tenancy.active_tenant()
    named = Generators.Tenancy.active_tenant()
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, first)

    %{first: first, named: named, user: user, password: password}
  end

  defp through_router(method, path, user, session) do
    build_conn(method, path)
    |> Plug.Test.init_test_session(session)
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
    |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
    |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))
  end

  defp token(user, password) do
    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    signed_in.__metadata__.token
  end

  @tag scenario: "accounts/FR-050/S1"
  test "a hand-constructed request naming a non-membered organization is refused", ctx do
    picked = through_router(:post, "/organizations/#{ctx.named.id}", ctx.user, %{})

    assert picked.status == 403
    assert Plug.Conn.get_resp_header(picked, "x-lagrange-binding-error") == ["not_a_member"]
    assert Plug.Conn.get_session(picked, "tenant_id") == nil

    forged =
      build_conn()
      |> Plug.Test.init_test_session(%{"tenant_id" => ctx.named.id})
      |> Plug.Conn.assign(:current_user, ctx.user)
      |> BindOrganization.call([])

    assert forged.halted
    assert forged.status == 403
    refute Map.has_key?(forged.assigns, :organizations)
    refute Plug.Conn.get_session(forged, "tenant_id") == ctx.first.id

    assert {:error, :not_a_member} =
             Binding.from_session(%{"tenant_id" => ctx.named.id}, ctx.user)
  end

  @tag scenario: "accounts/FR-050/S2"
  test "a reconnect after the membership was withdrawn is refused", ctx do
    membership = Generators.Accounts.membership(ctx.user, ctx.named)
    token = token(ctx.user, ctx.password)
    :ok = BoundSessions.bound(ctx.user, ctx.named.id, token, nil)
    session = %{"user_token" => token, "tenant_id" => ctx.named.id}

    :ok = Accounts.withdraw_membership!(membership, authorize?: false)

    assert {:error, {:redirect, %{to: "/organizations"}}} =
             live_isolated(
               Plug.Conn.assign(build_conn(), :current_user, ctx.user),
               LagrangeWeb.Test.BoundSessionLive,
               session: session
             )

    assert {:error, :not_a_member} = Binding.from_session(session, ctx.user)
  end
end
