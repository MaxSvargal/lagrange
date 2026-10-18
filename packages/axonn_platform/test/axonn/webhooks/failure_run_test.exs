defmodule Axonn.Webhooks.FailureRunTest do
  @moduledoc """
  `webhooks/FR-003` -- only consecutive failures disable an endpoint: a
  success between them starts the count again.
  """
  # Sync: sets the destination resolver and the webhooks config, both node-global.
  use Axonn.Platform.DataCase, async: false

  alias Axonn.Resource.Effects.Testing
  alias Axonn.Platform.TestSupport.Generators

  setup do
    destination = Application.get_env(:axonn, Axonn.Http.Destination)
    webhooks = Application.get_env(:axonn, Axonn.Webhooks)

    Application.put_env(:axonn, Axonn.Http.Destination,
      resolver: fn _host -> {:ok, [{93, 184, 215, 14}]} end
    )

    Application.put_env(:axonn, Axonn.Webhooks, Keyword.put(webhooks, :disable_after, 2))

    on_exit(fn ->
      if destination,
        do: Application.put_env(:axonn, Axonn.Http.Destination, destination),
        else: Application.delete_env(:axonn, Axonn.Http.Destination)

      Application.put_env(:axonn, Axonn.Webhooks, webhooks)
    end)

    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    {:ok, scope} = Axonn.Scope.for_tenant(tenant, actor: user)

    endpoint =
      Axonn.Webhooks.Endpoint
      |> Ash.Changeset.for_create(
        :register,
        %{url: "https://flappy.example.test/hook", event_types: ["run.completed"]},
        scope: scope
      )
      |> Ash.create!()

    %{tenant: tenant, endpoint: endpoint}
  end

  defp answer(status) do
    Req.Test.stub(Axonn.Webhooks.Delivery, &Plug.Conn.send_resp(&1, status, ""))
  end

  defp attempt(ctx, status) do
    answer(status)
    {:ok, _} = Axonn.Webhooks.publish(ctx.tenant.id, "run.completed", %{"run_id" => "r"})
    Testing.run_effects()
  end

  test "a success between two failures keeps the endpoint enabled", ctx do
    attempt(ctx, 503)
    attempt(ctx, 200)
    attempt(ctx, 503)

    endpoint = Ash.get!(Axonn.Webhooks.Endpoint, ctx.endpoint.id, authorize?: false)
    assert endpoint.enabled
    assert endpoint.failure_count == 1
  end
end
