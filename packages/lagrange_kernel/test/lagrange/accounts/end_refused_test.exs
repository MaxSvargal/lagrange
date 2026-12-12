defmodule Lagrange.Accounts.EndRefusedTest do
  @moduledoc """
  A product ends, in one call, the sessions its authority no longer admits,
  and an organization's live list leaves out idle sessions
  (`accounts/FR-074`).
  """
  # protects: accounts/FR-074 -- a session the product stopped admitting left open, a held password change ended, or an idle session listed as live
  # Sync: named_process -- the product authority's answers live in one named table.
  use Lagrange.Platform.DataCase,
    async: false,
    reason: "the product authority's answers live in one named table"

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

  # A member of `tenant` signed in and bound to it.
  defp bound(tenant) do
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)

    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    token = signed_in.__metadata__.token
    :ok = BoundSessions.bound(user, tenant.id, token, nil)
    {user, token}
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

  @tag scenario: "accounts/FR-074/S1"
  test "a changed rule reaches open sessions" do
    o = Generators.Tenancy.active_tenant()
    {m, m_token} = bound(o)
    {n, n_token} = bound(o)
    {p, p_token} = bound(o)

    {:ok, m_jti} = BoundSessions.jti(m_token)
    Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), BoundSessions.topic(m_jti))

    parent = self()
    id = "end-refused-#{inspect(make_ref())}"

    :telemetry.attach(
      id,
      [:lagrange, :accounts, :binding, :ended],
      fn _event, _measurements, metadata, _config -> send(parent, {:ended, metadata}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)

    Authority.sign_in(o.id, :admit, %{
      m.id => {:refuse, "access closed"},
      n.id => :change_password,
      p.id => :admit
    })

    assert 1 == BoundSessions.end_refused(o.id)

    m_id = m.id
    o_id = o.id
    assert_received {:ended, %{user_id: ^m_id, tenant_id: ^o_id, reason: :refused_by_product}}
    refute_received {:ended, _metadata}
    assert_received :disconnect
    refute row(o, m_token)

    # N's held password change and P's session stay open.
    assert row(o, n_token)
    assert row(o, p_token)
    assert signs_in?(n_token)
    assert signs_in?(p_token)
  end

  @tag scenario: "accounts/FR-074/S2"
  test "an idle session is not listed" do
    o = Generators.Tenancy.active_tenant()
    Authority.sign_in(o.id, :idle_after, Duration.new!(minute: 15))
    {m, m_token} = bound(o)
    {owner, owner_token} = bound(o)

    m_token
    |> then(&row(o, &1))
    |> Ash.Seed.update!(%{last_request_at: DateTime.add(DateTime.utc_now(), -20, :minute)})

    {:ok, scope} = Binding.bind(owner, o.id)
    listed = Accounts.bound_sessions!(scope: scope)

    refute Enum.any?(listed, &(&1.user_id == m.id))
    assert Enum.any?(listed, &(&1.id == row(o, owner_token).id))
  end
end
