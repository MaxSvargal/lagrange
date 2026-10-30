defmodule Lagrange.Engine.ExplainTest do
  @moduledoc "`engine/FR-470`: a pipeline the test kit compiles in the test env only is left unexplained."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Explain
  alias Lagrange.Engine.Pipeline.Info

  @tag subject: "Lagrange.Engine.Explain.pages/0#test-kit"
  test "a registered test kit pipeline that declares model options is not explained" do
    fixture = Lagrange.Engine.Test.FixtureProduct

    assert fixture in Lagrange.Engine.Pipelines.declared()
    assert Info.all_roles(fixture) != []
    refute Map.has_key?(Explain.pages(), fixture)
  end
end
