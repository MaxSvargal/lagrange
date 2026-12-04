defmodule LagrangeWeb.Live.MembershipHaltTest do
  @moduledoc "A withdrawn membership stops an open session (`accounts/FR-053`)."
  # Sync: shared_sandbox -- the live page reads the database from its own process.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{BoundSessions, User}
  alias Lagrange.Platform.TestSupport.Generators
  alias LagrangeWeb.Live.MembershipHook

  @endpoint LagrangeWebKit.TestEndpoint
  @within_five_seconds 5_000

  defp member(tenants) do
    {user, password} = Generators.Accounts.confirmed_user()
    memberships = Map.new(tenants, &{&1.id, Generators.Accounts.membership(user, &1)})

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    {user, signed_in.__metadata__.token, memberships}
  end

  defp open_page(user, token, tenant) do
    :ok = BoundSessions.bound(user, tenant.id, token, nil)

    {:ok, view, html} =
      live_isolated(
        Plug.Conn.assign(build_conn(), :current_user, user),
        LagrangeWeb.Test.BoundSessionLive,
        session: %{"user_token" => token, "tenant_id" => tenant.id}
      )

    assert html =~ "bound"
    view
  end

  defp withdraw(user, membership) do
    Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), Accounts.topic(user.id))
    :ok = Accounts.withdraw_membership!(membership, authorize?: false)

    user_id = user.id
    tenant_id = membership.tenant_id
    assert_receive {:membership_withdrawn, ^user_id, ^tenant_id}
  end

  @tag scenario: "accounts/FR-053/S1"
  test "a withdrawal stops the open session" do
    tenant = Generators.Tenancy.active_tenant()
    {user, token, memberships} = member([tenant])
    view = open_page(user, token, tenant)

    withdraw(user, memberships[tenant.id])

    assert_redirect(view, "/organizations", @within_five_seconds)
  end

  @tag scenario: "accounts/FR-053/S2"
  test "a session bound elsewhere keeps serving" do
    a = Generators.Tenancy.active_tenant()
    b = Generators.Tenancy.active_tenant()
    {user, token, memberships} = member([a, b])
    view = open_page(user, token, b)

    withdraw(user, memberships[a.id])

    assert render(view) =~ "bound"
    assert Process.alive?(view.pid)
  end

  @tag scenario: "accounts/FR-053/S3"
  test "a withdrawal and a suspension give distinct reasons" do
    withdrawn_in = Generators.Tenancy.active_tenant()
    {withdrawn, withdrawn_token, memberships} = member([withdrawn_in])
    withdrawn_page = open_page(withdrawn, withdrawn_token, withdrawn_in)

    suspended_in = Generators.Tenancy.active_tenant()
    {suspended, suspended_token, _memberships} = member([suspended_in])
    suspended_page = open_page(suspended, suspended_token, suspended_in)

    withdraw(withdrawn, memberships[withdrawn_in.id])

    admin = Generators.Accounts.platform_admin()
    {:ok, _tenant} = Lagrange.Tenancy.suspend_tenant(suspended_in, "non-payment", actor: admin)

    {withdrawal, _flash} = assert_redirect(withdrawn_page, @within_five_seconds)
    {suspension, _flash} = assert_redirect(suspended_page, @within_five_seconds)

    assert withdrawal == "/organizations"
    refute suspension == withdrawal
  end

  @tag scenario: "accounts/FR-053/S4"
  test "an indeterminate state refuses" do
    {user, _password} = Generators.Accounts.confirmed_user()

    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, current_user: user},
      private: %{live_temp: %{}, lifecycle: %Phoenix.LiveView.Lifecycle{}}
    }

    assert {:halt, halted} = MembershipHook.on_mount(:default, %{}, %{}, socket)
    assert halted.assigns.scope == nil
    assert halted.assigns.scope_error == :membership_indeterminate
    assert {:redirect, %{to: "/organizations"}} = halted.redirected
  end
end
