defmodule Lagrange.Webhooks.EndpointSecretTest do
  @moduledoc """
  `webhooks/FR-007`: an endpoint's signing secrets are declared secrets. An
  endpoint stored before the upgrade is sealed in place and signs as before;
  a rotation shows the new secret once and the previous one verifies until
  it expires.
  """
  # protects: webhook signing secrets are encrypted at rest and keep signing
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 2]

  alias Lagrange.Platform.TestSupport.Generators
  alias Lagrange.Resource.Effects.Testing
  alias Lagrange.Webhooks.{Endpoint, Signature}

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      Lagrange.Http.Destination => [resolver: fn _host -> {:ok, [{93, 184, 215, 14}]} end]
    })

    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    %{tenant: tenant, scope: scope_for(tenant, user)}
  end

  defp stored(id) do
    %{rows: [[secret, previous]]} =
      Lagrange.Platform.TestRepo.query!(
        "SELECT secret, previous_secret FROM webhook_endpoints WHERE id = $1",
        [Ecto.UUID.dump!(id)]
      )

    {secret, previous}
  end

  defp received do
    test = self()

    Req.Test.stub(Lagrange.Webhooks.Delivery, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:delivered, body, conn.req_headers})
      Plug.Conn.send_resp(conn, 200, "")
    end)
  end

  @tag scenario: "webhooks/FR-007/S1"
  @tag subject: "webhooks/FR-007/S1/an-old-endpoint-keeps-its-signature"
  test "an endpoint stored in clear before the upgrade is sealed in place and signs as before",
       ctx do
    shown = Signature.generate()
    id = Ash.UUIDv7.generate()

    Lagrange.Platform.TestRepo.query!(
      """
      INSERT INTO webhook_endpoints (id, tenant_id, url, secret, event_types, enabled, failure_count, inserted_at, updated_at)
      VALUES ($1, $2, 'https://old.example.test/hook', $3, ARRAY['run.completed'], true, 0, now(), now())
      """,
      [Ecto.UUID.dump!(id), Ecto.UUID.dump!(ctx.tenant.id), shown]
    )

    assert Lagrange.Webhooks.SealSecrets.run(Lagrange.Platform.TestRepo) == 1
    assert Lagrange.Webhooks.SealSecrets.run(Lagrange.Platform.TestRepo) == 0

    {secret, nil} = stored(id)
    refute secret =~ shown
    refute Base.decode64!(secret) =~ shown

    received()
    {:ok, _} = Lagrange.Webhooks.publish(ctx.tenant.id, "run.completed", %{"run_id" => "run_1"})
    Testing.run_effects()

    assert_received {:delivered, body, headers}
    now = headers |> List.keyfind("webhook-timestamp", 0) |> elem(1) |> String.to_integer()
    assert :ok = Signature.verify(body, headers, shown, now: now)
  end

  @tag scenario: "webhooks/FR-007/S2"
  @tag subject: "webhooks/FR-007/S2/rotation-still-shows-the-new-secret-once"
  test "a rotation shows the new secret once, a read shows neither, and the old one still verifies",
       ctx do
    {:ok, endpoint} =
      Lagrange.Webhooks.register_endpoint("https://new.example.test/hook", ["run.completed"],
        scope: ctx.scope
      )

    first = endpoint.__metadata__.secret
    assert first =~ ~r/^whsec_/

    {:ok, rotated} = Lagrange.Webhooks.rotate_endpoint_secret(endpoint, scope: ctx.scope)
    second = rotated.__metadata__.secret
    assert second =~ ~r/^whsec_/
    refute second == first

    {:ok, read} = Lagrange.Webhooks.get_endpoint(endpoint.id, scope: ctx.scope)
    shown = inspect(read, limit: :infinity, structs: false)
    refute shown =~ first
    refute shown =~ second

    {secret, previous} = stored(endpoint.id)
    refute secret =~ second
    refute previous =~ first

    assert Endpoint.signing_secrets(read) == [second, first]
  end
end
