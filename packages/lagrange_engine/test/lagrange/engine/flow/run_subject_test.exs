defmodule Lagrange.Engine.Flow.RunSubjectTest do
  @moduledoc "`engine/FR-557`: a run names the record it is for."
  # protects: engine/FR-557/S1 - runs_for/2 answers a record's runs,
  # newest first, and the run's events carry the subject.
  # protects: engine/FR-557/S2 - a subject the caller's scope cannot read
  # refuses admission with a reason naming it, and records no run.
  # guards: engine/FR-557 - admission stores the subject as a resource name
  # and a key, and a run admitted without one stores neither.
  use Lagrange.Engine.Test.DataCase, async: true

  require Ash.Query

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, :scope]

  # A record of the caller's tenant to stand as the subject: a run of its own.
  defp record(scope), do: Test.start(AskFlows.Write, %{"topic" => "dogs"}, scope: scope).run

  defp runs(tenant_id) do
    Run
    |> Ash.Query.filter(tenant_id == ^tenant_id)
    |> Ash.read!(authorize?: false)
  end

  @tag subject: "Lagrange.Engine.Flow.Runner#subject-stored"
  test "a run admitted with a subject stores it", %{scope: scope} do
    %Run{id: id} = record(scope)

    assert {:ok, run} =
             Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope, subject: {Run, id})

    assert {run.subject_resource, run.subject_id} == {"Lagrange.Engine.Run", id}
  end

  @tag subject: "Lagrange.Engine.Flow.Runner#subject-none-stored"
  test "a run admitted without a subject stores none", %{scope: scope} do
    assert {:ok, run} = Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope)
    assert {run.subject_resource, run.subject_id} == {nil, nil}
  end

  @tag scenario: "engine/FR-557/S2"
  test "a subject the caller cannot read is refused", %{scope: scope, tenant: tenant} do
    {_actor, other_scope} = Lagrange.Examples.Given.actor(:other_tenant, tenant)
    %Run{id: id} = record(other_scope)
    before = length(runs(tenant.id))

    assert {:error, error} =
             Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope, subject: {Run, id})

    assert Exception.message(error) =~ "Lagrange.Engine.Run #{id}"
    assert length(runs(tenant.id)) == before
  end

  @tag subject: "Lagrange.Engine.Flow.Runner#subject-missing-refused"
  test "a subject that does not exist is refused", %{scope: scope} do
    id = Ecto.UUID.generate()

    assert {:error, error} =
             Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope, subject: {Run, id})

    assert Exception.message(error) =~ "Lagrange.Engine.Run #{id}"
  end

  @tag scenario: "engine/FR-557/S1"
  test "a record finds its run", %{scope: scope} do
    %Run{id: id} = record(scope)

    {:ok, older} =
      Runner.start(AskFlows.Write, %{"topic" => "a"}, scope: scope, subject: {Run, id})

    {:ok, newer} =
      Runner.start(AskFlows.Write, %{"topic" => "b"}, scope: scope, subject: {Run, id})

    {:ok, _other} = Runner.start(AskFlows.Write, %{"topic" => "c"}, scope: scope)

    assert {:ok, runs} = Lagrange.Engine.Flow.runs_for({Run, id}, scope: scope)
    assert Enum.map(runs, & &1.id) == [newer.id, older.id]

    Test.settle(newer, scope)

    events =
      Lagrange.Engine.RunEvent
      |> Ash.Query.for_read(:for_run, %{run_id: newer.id})
      |> Ash.read!(authorize?: false)

    assert events != []

    assert Enum.all?(events, fn event ->
             {event.payload["subject_resource"], event.payload["subject_id"]} ==
               {"Lagrange.Engine.Run", id}
           end)
  end
end
