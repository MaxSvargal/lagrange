defmodule Lagrange.Accounts.WithdrawalSessionsTest do
  @moduledoc """
  A withdrawal ends the person's sessions in that organization and only
  there (`accounts/FR-073`).
  """
  # protects: accounts/FR-073 -- a dismissed member's session left serving, or a session in another organization ended with it
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{Binding, BoundSessions, Membership, User}
  alias Lagrange.Platform.Test.Authority
  alias Lagrange.Platform.Test.AuthorityProduct
  alias Lagrange.Platform.TestSupport.Generators

  require Ash.Query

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

  # A device signed in as the person and bound to `tenant`.
  defp device({user, password}, tenant) do
    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    token = signed_in.__metadata__.token
    :ok = BoundSessions.bound(user, tenant.id, token, nil)
    token
  end

  defp withdraw(user, tenant, actor) do
    Membership
    |> Ash.Query.filter(user_id == ^user.id and tenant_id == ^tenant.id)
    |> Ash.read_one!(authorize?: false)
    |> Ash.destroy(action: :withdraw, actor: actor)
  end

  defp listed(user, tenant, owner) do
    {:ok, scope} = Binding.bind(owner, tenant.id)
    Enum.filter(Accounts.bound_sessions!(scope: scope), &(&1.user_id == user.id))
  end

  defp signs_in?(token) do
    match?(
      {:ok, _},
      Helpers.authenticate_resource_from_session(User, %{"user_token" => token}, User, [])
    )
  end

  defp journal(user) do
    parent = self()
    id = "withdrawal-#{inspect(make_ref())}"
    user_id = user.id

    :telemetry.attach(
      id,
      [:lagrange, :accounts, :binding, :ended],
      fn
        _event, _measurements, %{user_id: ^user_id} = metadata, _config ->
          send(parent, {:ended, metadata})

        _event, _measurements, _metadata, _config ->
          :ok
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
  end

  @tag scenario: "accounts/FR-073/S1"
  test "a dismissed member's open sessions end" do
    o = Generators.Tenancy.active_tenant()
    {m, _} = person = member(o)
    {owner, _} = member(o)
    device(person, o)
    device(person, o)
    assert [_, _] = listed(m, o, owner)

    # What M's open live views listen on.
    Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), Accounts.topic(m.id))
    journal(m)

    assert :ok = withdraw(m, o, owner)

    o_id = o.id
    assert_received {:membership_withdrawn, _user_id, ^o_id}
    assert [] == listed(m, o, owner)

    assert_received {:ended, %{tenant_id: ^o_id, reason: :membership_withdrawn, session_id: one}}
    assert_received {:ended, %{tenant_id: ^o_id, reason: :membership_withdrawn, session_id: two}}
    assert is_binary(one) and is_binary(two) and one != two
  end

  @tag scenario: "accounts/FR-073/S2"
  test "another organization's session" do
    o = Generators.Tenancy.active_tenant()
    q = Generators.Tenancy.active_tenant()
    {m, _} = person = member([o, q])
    {owner, _} = member(o)
    {q_owner, _} = member(q)
    in_o = device(person, o)
    in_q = device(person, q)
    [%{id: q_row}] = listed(m, q, q_owner)
    journal(m)

    assert :ok = withdraw(m, o, owner)

    # The session in Q is still listed there, untold, and still serves
    # requests; a request records no new row.
    q_id = q.id
    refute_received {:ended, %{tenant_id: ^q_id}}
    assert [%{id: ^q_row}] = listed(m, q, q_owner)
    assert signs_in?(in_q)
    assert {:ok, _deadline} = BoundSessions.seen(m, q.id, in_q)
    assert [%{id: ^q_row}] = listed(m, q, q_owner)

    # The device that was bound to O binds Q on the same token.
    assert signs_in?(in_o)
    assert {:ok, _scope} = Binding.bind(m, q.id)
    :ok = BoundSessions.bound(m, q.id, in_o, o.id)
    assert [_, _] = listed(m, q, q_owner)
  end
end
