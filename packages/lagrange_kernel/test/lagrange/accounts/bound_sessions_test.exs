defmodule Lagrange.Accounts.BoundSessionsTest do
  @moduledoc """
  Each session bound to an organization is recorded with its last request,
  listed to the organization's members and ended one at a time
  (`accounts/FR-066`), and ends past the organization's idle limit
  (`accounts/FR-062`).
  """
  # protects: accounts/FR-066 -- a session listed or ended outside its organization, or by a member the access model does not let manage it
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{Binding, BoundSession, BoundSessions, User}
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  setup_all do
    Authority.start()
  end

  setup do
    with_config(:lagrange_kernel, product: AuthorityProduct)
    :ok
  end

  defp member(tenants) do
    {user, password} = Generators.Accounts.confirmed_user()
    Enum.each(List.wrap(tenants), &Generators.Accounts.membership(user, &1))
    {user, password}
  end

  defp session({user, password}, tenant) do
    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    token = signed_in.__metadata__.token
    :ok = BoundSessions.bound(user, tenant.id, token, nil)
    token
  end

  defp scope(user, tenant) do
    {:ok, scope} = Binding.bind(user, tenant.id)
    scope
  end

  defp row(tenant, token) do
    {:ok, jti} = BoundSessions.jti(token)

    BoundSession
    |> Ash.Query.for_read(:by_jti, %{jti: jti}, Lagrange.Scope.system_opts(tenant.id))
    |> Ash.read_one!()
  end

  defp signs_in?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  @tag scenario: "accounts/FR-066/S2"
  test "a member sees only their own sessions" do
    tenant = Generators.Tenancy.active_tenant()
    {k, _} = k_login = member(tenant)
    other = member(tenant)

    first = session(k_login, tenant)
    second = session(k_login, tenant)
    _theirs = session(other, tenant)

    Authority.answer(k, :live, false)
    Authority.answer(k, :end_session, false)

    listed = Accounts.bound_sessions!(scope: scope(k, tenant))

    assert Enum.map(listed, & &1.id) |> Enum.sort() ==
             Enum.sort([row(tenant, first).id, row(tenant, second).id])

    assert :ok = Accounts.end_bound_session(row(tenant, second).id, scope: scope(k, tenant))

    assert [%{id: id}] = Accounts.bound_sessions!(scope: scope(k, tenant))
    assert id == row(tenant, first).id
    refute signs_in?(second), "the ended session still signs in"
    assert signs_in?(first)

    {theirs_user, _} = other

    theirs =
      Enum.find(
        Ash.read!(BoundSession, Lagrange.Scope.system_opts(tenant.id)),
        &(&1.user_id == theirs_user.id)
      )

    assert {:error, %Ash.Error.Forbidden{}} =
             Accounts.end_bound_session(theirs.id, scope: scope(k, tenant))
  end

  @tag scenario: "accounts/FR-066/S3"
  test "another organization's session is out of reach" do
    o1 = Generators.Tenancy.active_tenant()
    o2 = Generators.Tenancy.active_tenant()
    p = member([o1, o2])
    {manager, _} = member(o1)

    in_o1 = session(p, o1)
    in_o2 = session(p, o2)

    assert [%{id: id}] = Accounts.bound_sessions!(scope: scope(manager, o1))
    assert id == row(o1, in_o1).id

    assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} =
             Accounts.end_bound_session(row(o2, in_o2).id, scope: scope(manager, o1))

    assert signs_in?(in_o2)
    assert row(o2, in_o2)
  end

  @tag subject: "Lagrange.Accounts.BoundSession/end-told"
  test "an ended session is told with the member who ended it, and its listeners hear it" do
    tenant = Generators.Tenancy.active_tenant()
    k = member(tenant)
    {manager, _} = member(tenant)
    token = session(k, tenant)
    {:ok, jti} = BoundSessions.jti(token)
    Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), BoundSessions.topic(jti))

    ref = make_ref()
    me = self()

    :telemetry.attach(
      "bound-sessions-#{inspect(ref)}",
      [:lagrange, :accounts, :binding, :ended],
      fn _event, _measurements, metadata, _ -> send(me, {ref, metadata}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach("bound-sessions-#{inspect(ref)}") end)

    assert :ok = Accounts.end_bound_session(row(tenant, token).id, scope: scope(manager, tenant))

    assert_receive :disconnect
    {k_user, _} = k
    assert_receive {^ref, %{reason: :ended_by_member, ended_by: ended_by, user_id: user_id}}
    assert ended_by == manager.id
    assert user_id == k_user.id
  end

  @tag subject: "Lagrange.Accounts.BoundSessions/idle"
  test "a session ends past the idle limit and never before it" do
    tenant = Generators.Tenancy.active_tenant()
    k = member(tenant)
    token = session(k, tenant)
    {k_user, _} = k
    Authority.sign_in(tenant.id, :idle_after, Duration.new!(minute: 15))

    last = row(tenant, token).last_request_at

    assert {:ok, %DateTime{}} =
             BoundSessions.due(tenant.id, token, DateTime.add(last, 15, :minute))

    assert {:ok, _} =
             BoundSessions.seen(k_user, tenant.id, token, DateTime.add(last, 10, :second))

    assert {:error, :idle} = BoundSessions.due(tenant.id, token, DateTime.add(last, 16, :minute))

    refute row(tenant, token)
    refute signs_in?(token)
  end

  @tag subject: "Lagrange.Accounts.BoundSessions/never"
  test "an organization with no idle limit keeps its sessions" do
    tenant = Generators.Tenancy.active_tenant()
    k = member(tenant)
    token = session(k, tenant)
    {k_user, _} = k

    assert {:ok, :never} =
             BoundSessions.seen(
               k_user,
               tenant.id,
               token,
               DateTime.add(DateTime.utc_now(), 30, :day)
             )

    assert row(tenant, token)
  end

  # The isolation kit's cases, without the per-member policy its actor cannot
  # pass (`Lagrange.Platform.TestSupport.Isolation`): the tenant alone keeps
  # one organization's sessions from another's.
  for {BoundSession, kind} = isolation_case <-
        Lagrange.Resource.Test.Isolation.cases(Lagrange.Accounts) do
    @tag subject: "Lagrange.Accounts.BoundSession/isolation"
    test "a #{kind} stays within its tenant" do
      assert Lagrange.Resource.Test.Isolation.check(
               unquote(Macro.escape(isolation_case)),
               Lagrange.Resource.Test.Isolation.two_tenants(),
               authorize?: false
             ) == :isolated
    end
  end
end
