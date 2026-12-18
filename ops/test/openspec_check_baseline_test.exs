defmodule Ops.OpenspecCheckBaselineTest do
  @moduledoc "Lagrange's `openspec/check.baseline` holds a row for every check of the registry (`verification/FR-9200`)."
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)

  @tag scenario: "verification/FR-9200/S6"
  test "every registry check enters with its baseline row" do
    rows = Gatehouse.OpenSpec.Scope.read(@root) || %{}

    assert Gatehouse.OpenSpec.checks() -- Map.keys(rows) == [],
           "add the row with `mix gatehouse.openspec.check --baseline` in the commit that adds the check"
  end
end
