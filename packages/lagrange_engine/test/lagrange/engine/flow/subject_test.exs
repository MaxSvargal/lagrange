defmodule Lagrange.Engine.Flow.SubjectTest do
  @moduledoc "`engine/FR-557`: a run stores the subject it was admitted for."
  # guards: engine/FR-557 - admission stores the subject as a resource name
  # and a key, and a run admitted without one stores neither.
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Flow.Runner
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]

  @tag subject: "Lagrange.Engine.Flow.Runner#subject-stored"
  test "a run admitted with a subject stores it", %{scope: scope} do
    id = Ecto.UUID.generate()

    assert {:ok, run} =
             Runner.start(AskFlows.Write, %{"topic" => "cats"},
               scope: scope,
               subject: {Lagrange.Engine.Test.Flows.Probe, id}
             )

    assert {run.subject_resource, run.subject_id} ==
             {"Lagrange.Engine.Test.Flows.Probe", id}
  end

  @tag subject: "Lagrange.Engine.Flow.Runner#subject-absent"
  test "a run admitted without a subject stores none", %{scope: scope} do
    assert {:ok, run} = Runner.start(AskFlows.Write, %{"topic" => "cats"}, scope: scope)
    assert {run.subject_resource, run.subject_id} == {nil, nil}
  end
end
