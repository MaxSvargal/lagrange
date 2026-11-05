defmodule Lagrange.Engine.Run.RecordActorTest do
  @moduledoc """
  `engine/FR-554`: admission stores the person a run acts for, through the
  configured actor persister, on a flow run and on a conversation run alike;
  `actor: :platform` stores no person, and a reference the caller writes
  itself is dropped.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  # protects: engine/FR-554 -- a run's snapshot names the person it was admitted for

  alias Lagrange.Engine
  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.ActorFlows.Approve
  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:tenant, scope: :platform_admin]
  setup %{tenant: tenant} do
    {user, _password} =
      Generators.Accounts.user(
        email: "cashier-#{System.unique_integer([:positive])}@example.test"
      )

    _membership = Generators.Accounts.membership(user, tenant)
    {:ok, person} = Lagrange.Scope.for_tenant(tenant, actor: user)
    %{user: user, person: person}
  end

  defp reference(user, tenant),
    do: %{"resource" => "Lagrange.Accounts.User", "id" => user.id, "tenant_id" => tenant.id}

  @tag subject: "Lagrange.Engine.Run.Changes.RecordActor/flow-run"
  test "a flow run admitted by a person names them", %{person: person, user: user, tenant: tenant} do
    {:ok, run} = Runner.start(Approve, %{"payment" => "p-1"}, scope: person)

    assert run.scope_snapshot["actor"] == reference(user, tenant)
  end

  @tag subject: "Lagrange.Engine.Run.Changes.RecordActor/conversation-run"
  test "a conversation run admitted through :admit names them too", %{
    scope: scope,
    person: person,
    user: user,
    tenant: tenant
  } do
    %{run: house} = Test.admit(Lagrange.Engine.Test.EchoPipeline, "hello", scope: scope)

    run =
      house
      |> Map.take([:tenant_id, :thread_id, :project_id, :instruction, :pipeline, :route])
      |> Map.merge(%{
        starting_stage: house.starting_stage,
        scope_snapshot: %{"tenant_id" => tenant.id}
      })
      |> Engine.admit_run!(scope: person, authorize?: false)

    assert run.scope_snapshot["actor"] == reference(user, tenant)
  end

  @tag subject: "Lagrange.Engine.Run.Changes.RecordActor/platform"
  test "actor: :platform stores no person", %{person: person} do
    {:ok, run} = Runner.start(Approve, %{"payment" => "p-1"}, scope: person, actor: :platform)

    assert run.scope_snapshot["actor"] == "platform"
  end

  @tag subject: "Lagrange.Engine.Run.Changes.RecordActor/forged-reference"
  test "a reference the caller wrote for someone else is dropped", %{scope: scope, tenant: tenant} do
    {other, _password} = Generators.Accounts.user()

    {:ok, run} =
      Engine.admit_flow_run(
        %{
          tenant_id: tenant.id,
          pipeline: :flow_actor_approve,
          starting_stage: :approve_payment,
          input: %{},
          scope_snapshot: %{"tenant_id" => tenant.id, "actor" => reference(other, tenant)}
        },
        scope: scope
      )

    refute Map.has_key?(run.scope_snapshot, "actor")
  end
end
