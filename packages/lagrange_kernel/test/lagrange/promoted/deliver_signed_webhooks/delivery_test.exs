defmodule Lagrange.Promoted.DeliverSignedWebhooks.DeliveryTest do
  @moduledoc """
  `webhooks/FR-003/S1` -- an unsubscribed endpoint gets nothing.
  `webhooks/FR-003/S2` -- a failing endpoint is retried with backoff.
  `webhooks/FR-003/S3` -- repeated failures disable the endpoint; a success between
  them starts the count again.
  `webhooks/FR-003/S4` -- a URL that turns private is not called.
  `webhooks/FR-003/S5` -- a delivery is replayed.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  require Ash.Query

  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Platform.TestSupport.Generators

  @public {93, 184, 215, 14}
  @private {10, 1, 2, 3}

  setup do
    resolve_to(@public)

    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    scope = scope_for(tenant, user)
    %{tenant: tenant, scope: scope}
  end

  defp resolve_to(address) do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Http.Destination => [resolver: fn _host -> {:ok, [address]} end]
    })
  end

  defp answer(status) do
    test = self()

    Req.Test.stub(Lagrange.Webhooks.Delivery, fn conn ->
      send(test, {:hit, conn.host, Plug.Conn.get_req_header(conn, "webhook-id")})
      Plug.Conn.send_resp(conn, status, "")
    end)
  end

  defp register(ctx, host, types) do
    Lagrange.Webhooks.Endpoint
    |> Ash.Changeset.for_create(
      :register,
      %{url: "https://#{host}/hook", event_types: types},
      scope: ctx.scope
    )
    |> Ash.create!()
  end

  defp publish(ctx, type \\ "run.completed") do
    {:ok, _deliveries} = Lagrange.Webhooks.publish(ctx.tenant.id, type, %{"run_id" => "run_1"})
  end

  defp deliveries(endpoint) do
    Lagrange.Webhooks.Delivery
    |> Ash.Query.filter(endpoint_id == ^endpoint.id)
    |> Ash.read!(authorize?: false)
  end

  defp reload(endpoint), do: Ash.get!(Lagrange.Webhooks.Endpoint, endpoint.id, authorize?: false)

  @tag subject: "webhooks/FR-003/only-the-endpoint-subscribed-to-the"
  test "only the endpoint subscribed to the published type gets a delivery", ctx do
    failures = register(ctx, "failures.example.test", ["run.failed"])
    completions = register(ctx, "completions.example.test", ["run.completed"])

    publish(ctx)

    assert deliveries(failures) == []
    assert [%{type: "run.completed"}] = deliveries(completions)
  end

  @tag subject: "webhooks/FR-003/two-500s-are-two-recorded-attempts"
  test "two 500s are two recorded attempts with a growing delay", ctx do
    endpoint = register(ctx, "flaky.example.test", ["run.completed"])
    answer(500)
    publish(ctx)

    Testing.run_effects()
    [first] = deliveries(endpoint)
    Testing.run_effects()
    [second] = deliveries(endpoint)

    assert second.attempts == 2
    assert second.response_code == 500
    refute second.status == :delivered

    assert DateTime.diff(second.next_attempt_at, second.last_attempt_at) >
             DateTime.diff(first.next_attempt_at, first.last_attempt_at)
  end

  @tag subject: "webhooks/FR-003/the-configured-run-of-failures-disables"
  test "the configured run of failures disables the endpoint and tells the tenant", ctx do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Webhooks =>
        Keyword.put(
          Lagrange.Config.get_env(:lagrange_platform, Lagrange.Webhooks, []),
          :disable_after,
          3
        )
    })

    endpoint = register(ctx, "down.example.test", ["run.completed"])
    answer(503)
    publish(ctx)

    for _attempt <- 1..3, do: Testing.run_effects()

    disabled = reload(endpoint)
    refute disabled.enabled
    assert disabled.failure_count == 3
    Testing.assert_effect(:notify_endpoint_disabled, key: endpoint.id)

    publish(ctx)
    assert [_only_the_first] = deliveries(endpoint)
  end

  @tag subject: "webhooks/FR-003/success-between-failures-restarts-the-count"
  test "a success between two failures keeps the endpoint enabled", ctx do
    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      Lagrange.Webhooks =>
        Keyword.put(
          Lagrange.Config.get_env(:lagrange_platform, Lagrange.Webhooks, []),
          :disable_after,
          2
        )
    })

    endpoint = register(ctx, "flappy.example.test", ["run.completed"])

    for status <- [503, 200, 503] do
      answer(status)
      publish(ctx)
      Testing.run_effects()
    end

    assert %{enabled: true, failure_count: 1} = reload(endpoint)
  end

  @tag subject: "webhooks/FR-003/a-host-that-resolves-privately-at"
  test "a host that resolves privately at delivery time is not called", ctx do
    endpoint = register(ctx, "rebound.example.test", ["run.completed"])
    answer(200)
    publish(ctx)
    resolve_to(@private)

    Testing.run_effects()

    refute_received {:hit, _host, _id}
    assert [delivery] = deliveries(endpoint)
    assert delivery.attempts == 1
    refute delivery.status == :delivered
    assert delivery.last_error =~ "private"
  end

  @tag subject: "webhooks/FR-003/a-replayed-delivery-reaches-the-endpoint"
  test "a replayed delivery reaches the endpoint again under the same id", ctx do
    endpoint = register(ctx, "replay.example.test", ["run.completed"])
    answer(200)
    publish(ctx)
    Testing.run_effects()

    assert [%{status: :delivered} = delivery] = deliveries(endpoint)
    assert_received {:hit, _host, [id]}

    assert {:ok, _replayed} = Lagrange.Webhooks.replay_delivery(delivery, scope: ctx.scope)
    Testing.run_effects()

    assert_received {:hit, _host, [^id]}
  end
end
