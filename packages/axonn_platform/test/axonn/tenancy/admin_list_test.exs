defmodule Axonn.Tenancy.AdminListTest do
  @moduledoc """
  What the admin's tenant list reads (`admin-console/FR-006`), read as an operator reads it:

    * `search_text` matches a tenant by its name or by any member's email;
    * `member_count` counts memberships;
    * `period_platform_tokens` sums platform-funded tokens in the tenant's
      current period only;
    * reading 50 tenants costs the same number of queries as reading 5.

  The operator password flag is global, so the module is `async: false`.
  """
  # Sync: flips the node-global operator password flag.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Metering
  alias Axonn.Operators
  alias Axonn.Operators.Totp
  alias Axonn.Tenancy.Tenant
  alias Axonn.Platform.TestSupport.Generators

  @load [:member_count, :period_platform_tokens]

  setup do
    previous = Application.get_env(:axonn, :operator_password_auth?)
    Application.put_env(:axonn, :operator_password_auth?, true)
    on_exit(fn -> Application.put_env(:axonn, :operator_password_auth?, previous) end)
    %{operator: operator!()}
  end

  defp operator! do
    email = "operator-#{System.unique_integer([:positive])}@example.test"
    {:ok, operator} = Operators.create_operator(email, authorize?: false)
    {:ok, token} = Operators.enrollment_token(operator)
    secret = Totp.new_secret()

    {:ok, operator} =
      operator
      |> Ash.Changeset.for_update(:enroll, %{
        token: token,
        password: "operator-horse-battery-staple",
        totp_secret: secret,
        totp_code: NimbleTOTP.verification_code(secret, time: System.os_time(:second) - 30)
      })
      |> Ash.update()

    operator
  end

  defp consume(tenant, quantity, overrides \\ []) do
    %{
      source: "admin-list-#{System.unique_integer([:positive])}",
      source_event_id: "evt-#{System.unique_integer([:positive])}",
      key_origin: :platform_synthesized,
      tenant_ref: to_string(tenant.id),
      unit: :input_tokens,
      backend_kind: :delegated_cli,
      funding_source: :platform_supplied,
      measurement: :self_reported,
      quantity: Decimal.new(quantity)
    }
    |> Map.merge(Map.new(overrides))
    |> Metering.record_consumption!(actor: Generators.Accounts.platform_admin())
  end

  defp read(ids, operator, query \\ & &1) do
    Tenant
    |> Ash.Query.filter(id in ^ids)
    |> query.()
    |> Ash.Query.load(@load)
    |> Ash.read!(actor: operator)
  end

  defp count_queries(fun) do
    handler = {__MODULE__, System.unique_integer([:positive])}
    test = self()

    :telemetry.attach(
      handler,
      [:axonn, :repo, :query],
      fn _event, _measurements, _metadata, _config ->
        if self() == test, do: send(test, {handler, :query})
      end,
      nil
    )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    count(handler, 0)
  end

  defp count(handler, n) do
    receive do
      {^handler, :query} -> count(handler, n + 1)
    after
      0 -> n
    end
  end

  @tag subject: "Axonn.Operators/search-matches-member-email-tenant"
  test "the search matches a member's email or the tenant's name, and nothing else",
       %{operator: operator} do
    {member, _password} = Generators.Accounts.confirmed_user()
    mine = Generators.Tenancy.active_tenant()
    other = Generators.Tenancy.active_tenant()
    Generators.Accounts.membership(member, mine)

    by = fn search ->
      [mine.id, other.id]
      |> read(operator, &Ash.Query.filter_input(&1, search_text: [contains: search]))
      |> Enum.map(& &1.id)
    end

    assert by.(to_string(member.email)) == [mine.id]
    assert by.(String.upcase(to_string(member.email))) == [mine.id]
    assert by.(other.name) == [other.id]
  end

  @tag subject: "Axonn.Operators/members-counted-period-platform-tokens"
  test "members are counted, and only this period's platform tokens are summed",
       %{operator: operator} do
    tenant = Generators.Tenancy.active_tenant()
    {a, _} = Generators.Accounts.confirmed_user()
    {b, _} = Generators.Accounts.confirmed_user()
    Generators.Accounts.membership(a, tenant)
    Generators.Accounts.membership(b, tenant)

    {from, _to} = Axonn.Billing.calendar_month()
    consume(tenant, 120)
    consume(tenant, 30, unit: :output_tokens)
    consume(tenant, 999, funding_source: :tenant_supplied)
    consume(tenant, 999, occurred_at: DateTime.add(from, -1))

    assert [row] = read([tenant.id], operator)
    assert row.member_count == 2
    assert row.period_platform_tokens == 150
  end

  @tag subject: "Axonn.Operators/50-costs-queries-5"
  test "reading 50 costs the queries reading 5 does", %{operator: operator} do
    tenants = for _ <- 1..50, do: Generators.Tenancy.active_tenant()
    for tenant <- tenants, do: consume(tenant, 10)
    ids = Enum.map(tenants, & &1.id)

    small = count_queries(fn -> read(Enum.take(ids, 5), operator) end)
    large = count_queries(fn -> assert length(read(ids, operator)) == 50 end)

    assert large == small, "5 tenants took #{small} queries, 50 took #{large}"
  end
end
