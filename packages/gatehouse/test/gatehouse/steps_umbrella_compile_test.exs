defmodule Gatehouse.StepsUmbrellaCompileTest do
  @moduledoc "`testing/FR-1400`: an umbrella's `compile` runs as a child process."
  use ExUnit.Case, async: true

  @tag subject: "Gatehouse.Steps/an umbrella's compile runs per child"
  test "compile counts as a task Mix runs per umbrella child, only in an umbrella" do
    assert Gatehouse.Steps.recursive?("compile", apps_path: "apps")
    refute Gatehouse.Steps.recursive?("compile", [])
  end
end
