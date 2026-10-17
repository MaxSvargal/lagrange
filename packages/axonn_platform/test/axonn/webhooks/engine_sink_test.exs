defmodule Axonn.Webhooks.EngineSinkTest do
  @moduledoc """
  `webhooks/FR-003` -- a run's terminal event publishes to a subscribed
  endpoint in the engine's transaction, and a rolled-back run sends nothing.
  """
  # Sync: sets the destination resolver, which is node-global.
  use Axonn.Platform.DataCase, async: false

  require Ash.Query

  alias Axonn.Engine
  alias Axonn.Engine.Events
  alias Axonn.Engine.RunEvent
  alias Axonn.Resource.Effects.Testing
  alias Axonn.TestSupport.Generators

  setup do
    destination = Application.get_env(:axonn, Axonn.Http.Destination)

    Application.put_env(:axonn, Axonn.Http.Destination,
      resolver: fn _host -> {:ok, [{93, 184, 215, 14}]} end
    )

    on_exit(fn ->
      if destination,
        do: Application.put_env(:axonn, Axonn.Http.Destination, destination),
        else: Application.delete_env(:axonn, Axonn.Http.Destination)
    end)

    tenant = Generators.Tenancy.active_tenant()
    {user, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(user, tenant)
    {:ok, member} = Axonn.Scope.for_tenant(tenant, actor: user)

    Axonn.Webhooks.Endpoint
    |> Ash.Changeset.for_create(
      :register,
      %{url: "https://runs.example.test/hook", event_types: ["run.completed"]},
      scope: member
    )
    |> Ash.create!()

    project = Generators.Hosting.project(owner_ref: tenant.id, name: "engine-sink")
    scope = [context: %{tenant_id: tenant.id}]
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :planner,
          instruction: "build the thing"
        },
        scope
      )

    %{tenant: tenant, run: run, scope: scope}
  end

  defp complete(ctx) do
    Engine.emit_run_event!(
      %{run_id: ctx.run.id, kind: :terminal, payload: %{state: :completed}},
      ctx.scope
    )
  end

  defp deliveries(ctx) do
    Axonn.Webhooks.Delivery
    |> Ash.Query.filter(tenant_id == ^ctx.tenant.id)
    |> Ash.read!(authorize?: false)
  end

  test "a completed run records one delivery effect for its subscribed endpoint", ctx do
    complete(ctx)

    assert [%{type: "run.completed"} = delivery] = deliveries(ctx)
    assert delivery.payload["data"]["run_id"] == ctx.run.id
    Testing.assert_effect(:deliver_webhook, key: delivery.id)
  end

  test "a rolled-back run publishes nothing", ctx do
    assert {:error, :rolled_back} =
             Events.transact(RunEvent, fn ->
               complete(ctx)
               {:error, :rolled_back}
             end)

    assert deliveries(ctx) == []
  end
end
