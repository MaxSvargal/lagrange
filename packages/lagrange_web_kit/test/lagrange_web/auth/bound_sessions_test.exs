defmodule LagrangeWeb.Auth.BoundSessionsTest do
  @moduledoc "A member ends another member's bound session, and its live page closes (`accounts/FR-066`)."
  # protects: accounts/FR-066 -- an ended session whose open page keeps serving, or whose next request is still signed in
  # Sync: shared_sandbox -- the live page reads the database from its own process.
  use Lagrange.Platform.DataCase, async: false

  @moduletag :capture_log

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{Binding, BoundSession, BoundSessions, User}
  alias Lagrange.Platform.TestSupport.Generators

  @endpoint LagrangeWebKit.TestEndpoint

  defp signed_in(tenant) do
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    {user, signed_in.__metadata__.token}
  end

  @tag scenario: "accounts/FR-066/S1"
  test "a manager ends a member's session", _ctx do
    tenant = Generators.Tenancy.active_tenant()
    {k, token} = signed_in(tenant)
    {a, _} = signed_in(tenant)
    :ok = BoundSessions.bound(k, tenant.id, token, nil)

    parent = self()
    id = "bound-sessions-#{inspect(make_ref())}"

    :telemetry.attach(
      id,
      [:lagrange, :accounts, :binding, :ended],
      fn _event, _measurements, metadata, _ -> send(parent, {:ended, metadata}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    {:ok, view, html} =
      live_isolated(
        Plug.Conn.assign(build_conn(), :current_user, k),
        LagrangeWeb.Test.BoundSessionLive,
        session: %{"user_token" => token, "tenant_id" => tenant.id}
      )

    assert html =~ "bound"

    {:ok, scope} = Binding.bind(a, tenant.id)
    [session] = Enum.filter(Accounts.bound_sessions!(scope: scope), &(&1.user_id == k.id))
    assert :ok = Accounts.end_bound_session(session.id, scope: scope)

    {path, _flash} = assert_redirect(view)
    assert path =~ "sign-in"

    next =
      build_conn(:get, "/organizations")
      |> Plug.Test.init_test_session(%{"user_token" => token, "tenant_id" => tenant.id})
      |> Plug.Conn.put_private(:phoenix_endpoint, @endpoint)
      |> Map.put(:secret_key_base, @endpoint.config(:secret_key_base))
      |> LagrangeWeb.Test.PickerRouter.call(LagrangeWeb.Test.PickerRouter.init([]))

    assert redirected_to(next) =~ "sign-in"

    k_id = k.id
    a_id = a.id
    tenant_id = tenant.id

    assert_receive {:ended,
                    %{
                      user_id: ^k_id,
                      tenant_id: ^tenant_id,
                      reason: :ended_by_member,
                      ended_by: ^a_id
                    }}

    refute Ash.read!(BoundSession, Lagrange.Scope.system_opts(tenant.id))
           |> Enum.any?(&(&1.user_id == k_id))
  end
end
