defmodule Lagrange.Engine.EventsTenantTopicTest do
  @moduledoc """
  A run's live topic names its tenant and `Events.join/2` joins only for that
  tenant (`engine/FR-618`).
  """
  use Lagrange.Engine.Test.DataCase, async: true

  import Lagrange.TestKit.Context, only: [tenant_opts: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Events
  alias Lagrange.Engine.Test.Generators

  setup do
    tenant_id = Ash.UUID.generate()
    project = Generators.project(owner_ref: tenant_id, name: "tenant-topic")
    scope = tenant_opts(tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "t"}, scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant_id,
          thread_id: thread.id,
          project_id: project.id,
          starting_stage: :shout,
          instruction: "build the thing"
        },
        scope
      )

    {:ok, tenant_id: tenant_id, run: run, scope: scope}
  end

  defp stranger_follows(topic_of, tenant_id) do
    parent = self()

    task =
      Task.async(fn ->
        result = Events.join(tenant_id, topic_of)
        send(parent, :joined)

        receive do
          {:run_event, data} -> {result, data}
        after
          500 -> {result, nil}
        end
      end)

    assert_receive :joined
    task
  end

  @tag scenario: "engine/FR-618/S1"
  test "a run's events reach the follower of its own tenant only", ctx do
    other = Ash.UUID.generate()
    assert :ok = Events.join(ctx.tenant_id, Events.topic(ctx.tenant_id, ctx.run.id))
    stranger = stranger_follows(Events.topic(other, ctx.run.id), other)

    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: :plan, payload: %{}}, ctx.scope)

    assert_receive {:run_event, %{run_id: run_id, kind: :plan}}, 5_000
    assert run_id == ctx.run.id
    assert {:ok_joined, nil} == {:ok_joined, elem(Task.await(stranger), 1)}
  end

  @tag scenario: "engine/FR-618/S2"
  test "a topic that does not name the tenant is refused and subscribes to nothing", ctx do
    other = Ash.UUID.generate()
    topic = Events.topic(ctx.tenant_id, ctx.run.id)

    assert {:error, :not_this_tenants} = Events.join(other, topic)

    Engine.emit_run_event!(%{run_id: ctx.run.id, kind: :plan, payload: %{}}, ctx.scope)
    refute_receive {:run_event, _}, 300
  end

  @tag scenario: "engine/FR-618/S3"
  test "an event with no tenant is published on its run's tenant topic", ctx do
    assert :ok = Events.join(ctx.tenant_id, Events.topic(ctx.tenant_id, ctx.run.id))

    event = %{
      id: Ash.UUID.generate(),
      run_id: ctx.run.id,
      tenant_id: nil,
      seq: 99,
      kind: :plan,
      stage_id: nil,
      payload: %{},
      occurred_at: DateTime.utc_now()
    }

    assert {:ok, :sent} = Events.publish(event)
    assert_receive {:run_event, %{seq: 99}}, 5_000
  end
end
