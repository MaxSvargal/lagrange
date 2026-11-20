defmodule Lagrange.Integrations.DeliverTest do
  @moduledoc """
  `platform/FR-292/S3`, `platform/FR-293/S1` to `S3` and `platform/FR-295/S1`:
  a provider's calls through its context are logged masked, a connection
  that keeps failing pauses and tells the organization once, a success
  resets the count, and a product's own provider delivers by declaration
  and one adapter.
  """
  # protects: deliveries through a connection, its failure count and the pause that tells the organization
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.{Connection, Failure, Receipt}
  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects.Testing

  @message %{to: "+15550100", text: "Your order is ready"}

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)
    %{tenant: tenant, owner: owner, scope: scope_for(tenant, owner)}
  end

  # The stub provider's service: a check passes; a delivery answers each of
  # `answers` in turn, then the last one again. Each delivery's form is told
  # to the test.
  defp service(answers) do
    test = self()
    {:ok, left} = Agent.start_link(fn -> answers end)

    Req.Test.stub(Integrations, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      case List.last(conn.path_info) do
        "check" ->
          Req.Test.json(conn, %{})

        operation ->
          send(test, {:called, operation, URI.decode_query(body)})

          answer =
            Agent.get_and_update(left, fn
              [answer] -> {answer, [answer]}
              [answer | rest] -> {answer, rest}
            end)

          case answer do
            :ok -> Req.Test.json(conn, %{"id" => "m-1"})
            status -> conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"error" => "no"})
          end
      end
    end)
  end

  defp connect(
         ctx,
         provider \\ :fake_sms,
         settings \\ %{login: "acme"},
         credentials \\ %{password: "s3cret-pw"}
       ) do
    %{
      provider: provider,
      name: "Texts",
      settings: settings,
      credentials: credentials
    }
    |> Integrations.create_connection!(scope: ctx.scope)
    |> Integrations.activate!(scope: ctx.scope)
    |> Integrations.make_default!(scope: ctx.scope)
  end

  defp reload(connection),
    do: Ash.get!(Connection, connection.id, tenant: connection.tenant_id, authorize?: false)

  defp subscribe(ctx) do
    Ash.Seed.seed!(Lagrange.Accounts.NotificationPreference, %{
      user_id: ctx.owner.id,
      tenant_id: ctx.tenant.id,
      subject: :integration_failing,
      channel: :email,
      enabled: true
    })
  end

  defp mails(acc \\ []) do
    receive do
      {:email, mail} -> mails([mail | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "platform/FR-292/S3"
  test "a delivery through the context is logged once, without the password", ctx do
    service([:ok])
    connection = connect(ctx)

    assert {:ok, %Receipt{external_id: "m-1"}} =
             Integrations.deliver(ctx.tenant.id, :sms, @message, reference: "msg-1")

    assert_received {:called, "deliver", %{"password" => "s3cret-pw"}}

    assert {:ok, %{results: [entry]}} =
             Integrations.exchanges_for_message(ctx.tenant.id, "msg-1", scope: ctx.scope)

    assert entry.connection_id == connection.id
    assert entry.operation == :deliver
    refute inspect(entry) =~ "s3cret-pw"
  end

  @tag scenario: "platform/FR-293/S1"
  test "the limit pauses the connection, the next delivery is refused, and members are told once",
       ctx do
    with_config(:lagrange_kernel, [
      {Lagrange.Integrations,
       [req_options: [plug: {Req.Test, Integrations}, retry: false], failure_limit: 3]}
    ])

    subscribe(ctx)
    service([503])
    connection = connect(ctx)

    # By name: a paused connection is no longer the default, which a
    # delivery naming none would answer as `:no_connection`.
    answers =
      for _ <- 1..4,
          do: Integrations.deliver(ctx.tenant.id, :sms, @message, connection: connection.id)

    assert [{:error, %Failure{}}, {:error, %Failure{}}, {:error, %Failure{}}, {:error, :paused}] =
             answers

    assert %{state: :paused, failure_count: 3, paused_reason: reason} = reload(connection)
    assert reason =~ "3 deliveries failed in a row"

    Testing.run_effects()
    Testing.run_effects()

    assert [mail] = Enum.filter(mails(), &(&1.to == [{"", to_string(ctx.owner.email)}]))
    assert mail.subject =~ "Texts"
  end

  @tag scenario: "platform/FR-293/S2"
  test "refused credentials pause the connection after one failure, with the provider's reason",
       ctx do
    service([401])
    connection = connect(ctx)

    assert {:error, %Failure{needs_person?: true}} =
             Integrations.deliver(ctx.tenant.id, :sms, @message)

    assert %{state: :paused, failure_count: 1, paused_reason: "no"} = reload(connection)
  end

  @tag scenario: "platform/FR-293/S3"
  test "a success resets the count", ctx do
    with_config(:lagrange_kernel, [
      {Lagrange.Integrations,
       [req_options: [plug: {Req.Test, Integrations}, retry: false], failure_limit: 3]}
    ])

    service([503, 503, :ok, 503, 503])
    connection = connect(ctx)

    for _ <- 1..5, do: Integrations.deliver(ctx.tenant.id, :sms, @message)

    assert %{state: :active, failure_count: 2} = reload(connection)
  end

  @tag scenario: "platform/FR-295/S1"
  test "a product's own provider delivers with the revealed credentials and settings, logged masked",
       ctx do
    service([:ok])

    connection =
      connect(ctx, :pager_gw, %{team: "ops"}, %{token: "t0ken-secret"})

    assert {:ok, %Receipt{external_id: "m-1"}} =
             Integrations.deliver(ctx.tenant.id, :pager, %{to: "p-7", text: "Disk full"},
               reference: "alert-1"
             )

    assert_received {:called, "page",
                     %{"team" => "ops", "token" => "t0ken-secret", "to" => "p-7"}}

    assert {:ok, %{results: [entry]}} =
             Integrations.exchanges_for_message(ctx.tenant.id, "alert-1", scope: ctx.scope)

    assert entry.connection_id == connection.id
    refute inspect(entry) =~ "t0ken-secret"
  end
end
