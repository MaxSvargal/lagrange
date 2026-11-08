defmodule Lagrange.Engine.Flow.EntryTest do
  @moduledoc "`engine/FR-574`: one public entry starts, signals and reads a process run."
  # protects: engine/FR-574/S1 - Flow.start/3 and Flow.signal/4 move a run past
  # its signal wait to its end, read through Flow.status/2.
  # Sync: node_global -- drains the shared stages queue.
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Flow
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.Flows.Approval

  @moduletag given: [:tenant, scope: :platform_admin]

  @tag scenario: "engine/FR-574/S1"
  test "a run started, parked and signalled through the entry ends done", %{scope: scope} do
    assert {:ok, run} = Flow.start(Approval, %{}, scope: scope)
    assert Test.settle(run, scope).run.state == :waiting

    assert :ok = Flow.signal(run.id, :approved, %{"by" => "owner"}, scope: scope)
    Test.settle(run, scope)

    assert {:ok, status} = Flow.status(run.id, scope: scope)
    assert status.state == :completed
    assert status.outcome == :completed
    assert status.finished == [:approval_draft, :await_approval, :approval_release]
  end
end
