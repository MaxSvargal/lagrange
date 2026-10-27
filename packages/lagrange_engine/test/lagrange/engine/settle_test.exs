defmodule Lagrange.Engine.SettleTest do
  @moduledoc "`testing/FR-067`: a test settles a run's stage work through the kit."
  use Lagrange.Engine.Test.Case, async: true

  alias Lagrange.Engine.Test.EchoPipeline

  @tag subject: "testing/FR-067/settle-runs-the-run-to-its-end"
  test "settle runs a run, given or by id, to its end", %{scope: scope} do
    admitted = admit(EchoPipeline, "say it", scope: scope, from: :say)

    report = settle(admitted.run.id, scope)

    assert report.stop == :ended
    assert Enum.map(report.stages, & &1.role) == [:say]
    assert settle(report.run, scope).stop == :ended
  end
end
