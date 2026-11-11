# guards: verification/FR-1016, verification/FR-1018, mix openspec.check runs the lessons and citations checks
defmodule Ops.LearnStepsTest do
  use ExUnit.Case, async: true

  @tag subject: "Ops.Gates.list/1/openspec-check-runs-lessons-and-citations"
  test "openspec_check lists the lessons and citations checks" do
    names = Enum.map(Ops.Gates.list(:openspec_check), & &1.name)

    assert "lessons" in names
    assert "citations" in names
  end
end
