defmodule Lagrange.Engine.Flow.DetachedChildTest do
  @moduledoc "`engine/FR-607`: a detached child runs beside its parent and is read at the join."
  # Sync: node_global -- drains the shared stages queue across a parent and its child.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Flow.Signals
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Stage
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.Flows

  require Ash.Query

  @moduletag given: [:tenant, scope: :platform_admin]

  defp child_id(run_id) do
    Stage
    |> Ash.Query.filter(run_id == ^run_id and role == :build)
    |> Ash.read_one!(authorize?: false)
    |> Map.fetch!(:input)
    |> Map.fetch!("child_run_id")
  end

  defp state(run_id), do: Ash.get!(Run, run_id, authorize?: false).state

  # The parent parked at its gate, with its child settled where it waits.
  defp parked(flow, scope) do
    parent = Test.run(flow, %{}, scope: scope)
    child = child_id(parent.run.id)
    Test.settle(child, scope)
    {Test.resume(parent), child}
  end

  @tag scenario: "engine/FR-607/S1"
  test "the parent opens its gate while the detached child still runs", %{scope: scope} do
    {parent, child} = parked(Flows.Joining, scope)

    assert parent.gate
    assert parent.run.state == :awaiting_input
    assert state(child) in [:admitted, :running, :waiting]
  end

  @tag scenario: "engine/FR-607/S2"
  test "the join cancels a running child and reads the last result it recorded",
       %{scope: scope} do
    {parent, child} = parked(Flows.Joining, scope)

    done = Test.answer(parent, :approve)

    assert done.run.state == :completed
    assert state(child) == :cancelled

    assert %{"read" => %{"state" => "cancelled", "result" => %{"step" => "detached_draft"}}} =
             Signals.last_result(done.run.id)
  end

  @tag scenario: "engine/FR-607/S3"
  test "a signal the step forwards reaches the child with its payload", %{scope: scope} do
    {parent, child} = parked(Flows.Joining, scope)

    Test.signal(parent, :plan_revised, %{"version" => 2})
    Test.settle(child, scope)

    assert state(child) == :completed
    assert Signals.last_result(child) == %{"revised" => %{"version" => 2}}

    done = Test.answer(Test.resume(parent), :approve)

    assert %{"read" => %{"state" => "completed", "result" => %{"revised" => %{"version" => 2}}}} =
             Signals.last_result(done.run.id)
  end

  @tag scenario: "engine/FR-607/S4"
  test "a failed child is recorded on the parent, which runs on and joins the failure",
       %{scope: scope} do
    {parent, child} = parked(Flows.JoiningFailed, scope)

    assert state(child) == :failed
    assert parent.run.state == :awaiting_input

    assert Enum.any?(
             parent.events,
             &(&1.kind == :signal_received and &1.payload["name"] == "child_finished" and
                 &1.payload["payload"]["state"] == "failed")
           )

    done = Test.answer(parent, :approve)

    assert done.run.state == :completed
    assert %{"read" => %{"state" => "failed"}} = Signals.last_result(done.run.id)
  end

  @tag subject: "Lagrange.Engine.Flow.Runner/detached-child-ends-with-parent"
  test "a parent that stops cancels its detached child still running", %{scope: scope} do
    {parent, child} = parked(Flows.Joining, scope)

    assert {:ok, _cancelled} = Lagrange.Engine.Cancellation.cancel(parent.run, :cancelled_by_user)
    Test.settle(child, scope)

    assert state(child) == :cancelled
  end

  defp house_run do
    tenant = Lagrange.Engine.Test.Generators.Tenancy.active_tenant()
    scope = Lagrange.TestKit.Context.scope_for(tenant.id)
    project = Lagrange.Engine.Test.Generators.project(owner_ref: tenant.id, name: "house")
    thread = Lagrange.Engine.open_thread!(tenant.id, project.id, %{title: "house"}, scope: scope)

    run =
      Lagrange.Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: "house",
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    {Lagrange.Engine.start_run!(run, %{current_stage: :shout}, scope: scope), scope}
  end

  @tag subject: "Lagrange.Engine.Flow/start-child-from-house-run"
  test "a house run starts a detached child that takes a signal and is joined finished" do
    {parent, scope} = house_run()

    assert {:ok, child} =
             Lagrange.Engine.Flow.start_child(parent, Flows.DetachedWork, %{}, authorize?: false)

    assert child.parent_run_id == parent.id
    Test.settle(child.id, scope)
    assert state(child.id) == :waiting

    assert :ok =
             Lagrange.Engine.Flow.signal(child.id, :plan_revised, %{"version" => 2},
               authorize?: false
             )

    Test.settle(child.id, scope)

    assert %{"state" => "completed", "result" => %{"revised" => %{"version" => 2}}} =
             Lagrange.Engine.Flow.join_child(parent, child.id)
  end

  @tag subject: "Lagrange.Engine.Flow/join-child-cancels-running"
  test "joining a waiting child cancels it and reads its last result" do
    {parent, scope} = house_run()

    {:ok, child} =
      Lagrange.Engine.Flow.start_child(parent, Flows.DetachedWork, %{}, authorize?: false)

    Test.settle(child.id, scope)

    assert %{"state" => "cancelled", "result" => %{"step" => "detached_draft"}} =
             Lagrange.Engine.Flow.join_child(parent, child.id)

    assert state(child.id) == :cancelled
  end

  @tag subject: "Lagrange.Engine.Flow/join-child-parent-only"
  test "a run joins only its own children" do
    {parent, scope} = house_run()
    {other, _scope} = house_run()

    {:ok, child} =
      Lagrange.Engine.Flow.start_child(parent, Flows.DetachedWork, %{}, authorize?: false)

    Test.settle(child.id, scope)

    assert_raise ArgumentError, ~r/not a child/, fn ->
      Lagrange.Engine.Flow.join_child(other, child.id)
    end

    assert state(child.id) == :waiting
  end

  @tag subject: "Lagrange.Engine.Run.Changes.CancelChildren/house-parent"
  test "a house parent that stops cancels its detached child" do
    {parent, scope} = house_run()

    {:ok, child} =
      Lagrange.Engine.Flow.start_child(parent, Flows.DetachedWork, %{}, authorize?: false)

    Test.settle(child.id, scope)

    assert {:ok, _cancelled} = Lagrange.Engine.Cancellation.cancel(parent, :cancelled_by_user)
    Test.settle(child.id, scope)

    assert state(child.id) == :cancelled
  end

  defp compile(body) do
    name = "Lagrange.Engine.Flow.DetachedChildTest.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Flow

      conversation(false)
      capacity(holds_tenant_slot?: false)

      flow do
        #{body}
      end
    end
    """)
  end

  @tag subject: "Lagrange.Engine.Flow.Dsl.Verifiers.StepsResolve#detached"
  test "a join that names no later step, or forwarding without detaching, refuses the build" do
    assert_raise Spark.Error.DslError, ~r/joins_at names :first, which is no later step/, fn ->
      compile("""
      step :first, run: Lagrange.Engine.Test.Flows.Bodies.Mark
      flow :build, Lagrange.Engine.Test.Flows.DetachedWork, detached: true, joins_at: :first
      """)
    end

    assert_raise Spark.Error.DslError, ~r/forwards: belongs to a detached step/, fn ->
      compile("""
      flow :build, Lagrange.Engine.Test.Flows.DetachedWork, forwards: [:plan_revised]
      step :after, run: Lagrange.Engine.Test.Flows.Bodies.Mark
      """)
    end
  end
end
