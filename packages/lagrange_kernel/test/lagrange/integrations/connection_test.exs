defmodule Lagrange.Integrations.ConnectionTest do
  @moduledoc """
  `platform/FR-289/S1`, `platform/FR-290/S1` and `S2`, `platform/FR-292/S1`
  and `S2`: an organization connects only declared providers, a connection
  is used only after its check passes and again after new credentials, and
  it belongs to one organization and never shows its credentials.
  """
  # protects: the connection's check before use, its tenant, and its hidden credentials
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Failure
  alias Lagrange.Platform.TestSupport.Generators

  @message %{to: "+15550100", text: "Your order is ready"}

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, scope: scope_for(tenant, owner)}
  end

  # The stub provider's service: `check` answers `check`, `deliver` answers
  # 200 with an id; each call is reported to the test.
  defp service(check) do
    test = self()

    Req.Test.stub(Integrations, fn conn ->
      operation = conn.path_info |> List.last() |> String.to_existing_atom()
      send(test, {:called, operation})

      case {operation, check} do
        {:check, {status, error}} ->
          conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"error" => error})

        {:check, :pass} ->
          Req.Test.json(conn, %{})

        {:deliver, _check} ->
          Req.Test.json(conn, %{"id" => "m-1"})
      end
    end)
  end

  defp connect(ctx) do
    Integrations.create_connection!(
      %{
        provider: :fake_sms,
        name: "Texts",
        settings: %{login: "acme"},
        credentials: %{password: "s3cret-pw"}
      },
      scope: ctx.scope
    )
  end

  defp state(connection),
    do:
      Ash.get!(Integrations.Connection, connection.id,
        authorize?: false,
        tenant: connection.tenant_id
      ).state

  @tag scenario: "platform/FR-289/S1"
  test "a connection to a provider the product does not declare is refused, naming it", ctx do
    assert {:error, error} =
             Integrations.create_connection(%{provider: :nowhere, name: "Elsewhere"},
               scope: ctx.scope
             )

    assert Exception.message(error) =~ "provider :nowhere is not declared"
    assert Integrations.connections!(ctx.tenant.id, scope: ctx.scope) == []
  end

  @tag scenario: "platform/FR-290/S1"
  test "a failing check keeps the connection a draft, names the answer, and nothing is sent through it",
       ctx do
    service({401, "login refused"})
    connection = connect(ctx)

    assert {:error, error} = Integrations.activate(connection, scope: ctx.scope)
    assert Exception.message(error) =~ "login refused"
    assert_received {:called, :check}
    assert state(connection) == :draft

    assert {:error, %Failure{permanent?: true}} =
             Integrations.deliver(ctx.tenant.id, :sms, @message, connection: connection.id)

    refute_received {:called, :deliver}
  end

  @tag scenario: "platform/FR-290/S2"
  test "new credentials return an active connection to draft until a passing check", ctx do
    service(:pass)
    connection = connect(ctx)
    assert {:ok, %{state: :active} = active} = Integrations.activate(connection, scope: ctx.scope)

    assert {:ok, %{state: :draft} = draft} =
             Integrations.replace_credentials(active, %{password: "an0ther-pw"}, scope: ctx.scope)

    assert {:error, %Failure{}} =
             Integrations.deliver(ctx.tenant.id, :sms, @message, connection: connection.id)

    refute_received {:called, :deliver}

    assert {:ok, %{state: :active}} = Integrations.activate(draft, scope: ctx.scope)

    assert {:ok, _receipt} =
             Integrations.deliver(ctx.tenant.id, :sms, @message, connection: connection.id)

    assert_received {:called, :deliver}
  end

  @tag scenario: "platform/FR-292/S1"
  test "another organization's delivery naming the connection is refused as if it did not exist",
       ctx do
    service(:pass)
    connection = connect(ctx)
    {:ok, _active} = Integrations.activate(connection, scope: ctx.scope)
    other = Generators.Tenancy.active_tenant()

    assert {:error, :no_connection} =
             Integrations.deliver(other.id, :sms, @message, connection: connection.id)

    assert {:error, :no_connection} =
             Integrations.deliver(other.id, :sms, @message, connection: Ash.UUIDv7.generate())

    refute_received {:called, :deliver}
  end

  @tag scenario: "platform/FR-292/S2"
  test "the creator reads the settings and never the credentials", ctx do
    created = connect(ctx)
    [read] = Integrations.connections!(ctx.tenant.id, scope: ctx.scope)

    assert read.id == created.id
    assert read.settings["login"] == "acme"

    for shown <- [created, read] do
      refute inspect(shown, limit: :infinity, printable_limit: :infinity, structs: false) =~
               "s3cret-pw"
    end

    %{rows: [[stored]]} =
      Lagrange.Platform.TestRepo.query!(
        "SELECT credentials FROM integration_connections WHERE id = $1",
        [Ecto.UUID.dump!(created.id)]
      )

    refute stored =~ "s3cret-pw"
  end
end
