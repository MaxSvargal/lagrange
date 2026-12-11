defmodule Lagrange.Accounts.BoundSessionJournalTest do
  @moduledoc """
  A bound session records the client it bound from, and an organization's
  live session list shows it (`accounts/FR-072`).
  """
  # protects: accounts/FR-072 -- an owner who cannot tell where a session came from
  use Lagrange.Platform.DataCase, async: true

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias AshAuthentication.{Info, Strategy}
  alias Lagrange.Accounts
  alias Lagrange.Accounts.{Binding, BoundSessions, User}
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

  @established [:lagrange, :accounts, :binding, :established]
  @ended [:lagrange, :accounts, :binding, :ended]

  defp member(tenant) do
    {user, password} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(user, tenant)
    {user, device(user, password), password}
  end

  # One more device signed in as `user`: a token of its own.
  defp device(user, password) do
    {:ok, signed_in} =
      Strategy.action(Info.strategy!(User, :password), :sign_in, %{
        "email" => user.email,
        "password" => password
      })

    signed_in.__metadata__.token
  end

  # A journal: every binding start and end of `user`, in order.
  defp journal(user) do
    parent = self()
    id = "journal-#{inspect(make_ref())}"
    user_id = user.id

    :telemetry.attach_many(
      id,
      [@established, @ended],
      fn
        event, _measurements, %{user_id: ^user_id} = metadata, _config ->
          send(parent, {:journal, List.last(event), metadata})

        _event, _measurements, _metadata, _config ->
          :ok
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
  end

  defp tokens_in(metadata, tokens) do
    text = inspect(metadata)
    Enum.filter(tokens, &String.contains?(text, &1))
  end

  @tag scenario: "accounts/FR-072/S1"
  test "an owner sees where a session came from" do
    tenant = Generators.Tenancy.active_tenant()
    {m, token, _password} = member(tenant)
    {owner, _token, _password} = member(tenant)

    :ok =
      BoundSessions.bound(m, tenant.id, token, nil, %{
        client_address: "203.0.113.7",
        user_agent: "Firefox/140"
      })

    {:ok, scope} = Binding.bind(owner, tenant.id)

    assert [session] =
             Enum.filter(Accounts.bound_sessions!(scope: scope), &(&1.user_id == m.id))

    assert session.client_address == "203.0.113.7"
    assert session.user_agent == "Firefox/140"
  end

  @tag scenario: "accounts/FR-072/S2"
  test "a journal pairs a start with its end" do
    tenant = Generators.Tenancy.active_tenant()
    {m, first, password} = member(tenant)
    second = device(m, password)
    journal(m)

    :ok = BoundSessions.bound(m, tenant.id, first, nil)
    :ok = BoundSessions.bound(m, tenant.id, second, nil)
    # A re-binding to the same organization starts nothing new.
    :ok = BoundSessions.bound(m, tenant.id, second, tenant.id)
    :ok = BoundSessions.left(m, tenant.id, second, :sign_out)

    assert_receive {:journal, :established, %{tenant_id: tid, session_id: one} = start_one}
    assert tid == tenant.id
    assert_receive {:journal, :established, %{tenant_id: ^tid, session_id: two} = start_two}
    assert_receive {:journal, :ended, %{tenant_id: ^tid, reason: :sign_out} = ended}
    refute_received {:journal, _event, _metadata}

    assert is_binary(one) and is_binary(two) and one != two
    assert ended.session_id == two
    assert [] == Enum.flat_map([start_one, start_two, ended], &tokens_in(&1, [first, second]))

    {:ok, jti} = BoundSessions.jti(second)
    assert [] == Enum.flat_map([start_one, start_two, ended], &tokens_in(&1, [jti]))
  end

  @tag scenario: "accounts/FR-072/S3"
  test "a switch starts a session in the organization entered" do
    o = Generators.Tenancy.active_tenant()
    q = Generators.Tenancy.active_tenant()
    {m, token, _password} = member(o)
    Generators.Accounts.membership(m, q)

    :ok = BoundSessions.bound(m, o.id, token, nil)
    journal(m)
    :ok = BoundSessions.bound(m, q.id, token, o.id)

    o_id = o.id
    q_id = q.id
    assert_receive {:journal, :ended, %{tenant_id: ^o_id, reason: :switch, session_id: left}}
    assert_receive {:journal, :established, %{tenant_id: ^q_id, session_id: entered}}
    assert is_binary(left) and is_binary(entered) and left != entered
  end
end
