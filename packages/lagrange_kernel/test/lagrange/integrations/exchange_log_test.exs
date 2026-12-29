defmodule Lagrange.Integrations.ExchangeLogTest do
  @moduledoc """
  `platform/FR-284/S1` to `S3`, `platform/FR-287/S1` and `S2`: a call with a
  log context leaves one entry and a call without leaves none, and members
  read their organization's entries for a message, newest first, and no
  other organization's.
  """
  # protects: one exchange entry per logged call, read only within its organization
  use Lagrange.Platform.DataCase, async: true

  # Every refused logged call logs one masked warning.
  @moduletag :capture_log

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.ExchangeLogEntry
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)

    Req.Test.stub(__MODULE__, fn conn ->
      conn |> Plug.Conn.put_status(422) |> Req.Test.json(%{"error" => "unknown recipient"})
    end)

    %{
      tenant: tenant,
      owner: owner,
      scope: scope_for(tenant, owner),
      connection_id: Ash.UUIDv7.generate()
    }
  end

  defp call(log_opts) do
    Lagrange.Http.request(
      :fake_sms,
      [
        method: :post,
        url: "https://sms.example/send",
        json: %{to: "+15550100"},
        plug: {Req.Test, __MODULE__}
      ],
      log_opts
    )
  end

  defp entries(tenant_id) do
    Ash.read!(ExchangeLogEntry, tenant: tenant_id, authorize?: false)
  end

  defp log(ctx, message_ref, operation \\ :deliver) do
    %{
      tenant_id: ctx.tenant.id,
      connection_id: ctx.connection_id,
      message_ref: message_ref,
      operation: operation
    }
  end

  @tag scenario: "platform/FR-284/S1"
  test "a refused call leaves one entry naming the organization, connection and message", ctx do
    assert {:error, %{kind: :refused, status: 422}} = call(log: log(ctx, "m-1"))

    assert [entry] = entries(ctx.tenant.id)
    assert entry.connection_id == ctx.connection_id
    assert entry.message_ref == "m-1"
    assert entry.operation == :deliver
    assert entry.outcome == :refused
    assert entry.response["status"] == 422
    assert entry.response["body"] =~ "unknown recipient"
    assert entry.request["url"] == "https://sms.example/send"
    assert is_integer(entry.duration_ms) and entry.duration_ms >= 0
  end

  # A real pool holds the caller's transaction, apart from the sandbox's connection.
  @tag scenario: "platform/FR-284/S2"
  test "a rolled back transaction around the call keeps its entry", ctx do
    {:ok, pool} = Repo.start_link(name: nil, pool: DBConnection.ConnectionPool, pool_size: 1)
    sandboxed = Repo.put_dynamic_repo(pool)

    assert {:error, :undone} =
             Repo.transaction(fn ->
               {:error, %{kind: :refused}} = call(log: log(ctx, "m-1"))
               Repo.rollback(:undone)
             end)

    Repo.put_dynamic_repo(sandboxed)

    assert [%{message_ref: "m-1", outcome: :refused}] = entries(ctx.tenant.id)
  end

  @tag scenario: "platform/FR-284/S3"
  test "the same call without a log context writes nothing and answers the same", ctx do
    logged = call(log: log(ctx, "m-1"))
    [_entry] = entries(ctx.tenant.id)

    assert call([]) == logged
    assert [_entry] = entries(ctx.tenant.id)
  end

  @tag scenario: "platform/FR-287/S1"
  test "a member reads a message's entries newest first", ctx do
    for operation <- [:check, :deliver, :lookup], do: call(log: log(ctx, "m-7", operation))
    call(log: log(ctx, "m-8"))

    assert {:ok, listed} =
             Integrations.exchanges_for_message(ctx.tenant.id, "m-7", scope: ctx.scope)

    assert Enum.map(listed.results, & &1.operation) == [:lookup, :deliver, :check]
  end

  @tag scenario: "platform/FR-287/S2"
  test "a member of another organization reads none of them", ctx do
    call(log: log(ctx, "m-7"))
    other = Generators.Tenancy.active_tenant()
    {stranger, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(stranger, other)
    scope = scope_for(other, stranger)

    assert {:ok, %{results: []}} =
             Integrations.exchanges_for_message(other.id, "m-7", scope: scope)

    assert {:error, %Ash.Error.Forbidden{}} =
             Integrations.exchanges_for_message(ctx.tenant.id, "m-7", scope: scope)

    assert {:ok, %{results: []}} =
             Integrations.exchanges_for_connection(other.id, ctx.connection_id, scope: scope)
  end
end
