defmodule Axonn.Promoted.GroupRoleOptionsByConcern.GroupedOptionsTest do
  @moduledoc """
  Promoted out of the archived change group-role-options-by-concern.

  `agents/FR-472/S1` -- the build pipeline declares by concern and reads the same.
  `agents/FR-472/S2` -- a flat option refuses the build.
  `agents/FR-472/S3` -- an option under the wrong concern refuses the build.
  `agents/FR-472/S4` -- an option past the ceiling is caught.
  """
  use ExUnit.Case, async: true

  @tag subject: "Axonn.Engine.RoleOptions/option-past-ceiling-is-caught"
  test "an option past the ceiling is caught" do
    count = length(Axonn.Engine.RoleOptions.all())

    assert {:error, message} = Axonn.Engine.RoleOptions.within_ceiling(count - 1)
    assert message =~ "ops/baselines/role_options.ceiling"
    assert :ok = Axonn.Engine.RoleOptions.within_ceiling(count)
  end

  defp compile(options) do
    name = "Axonn.Promoted.GroupRoleOptionsByConcern.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Axonn.Engine.Pipeline.Dsl

      roles do
        role :worker, label: "Work", not_implemented: "a probe"
      end

      model do
        role_options :worker, #{options}
      end

      pipeline do
        stage :worker, next: :complete
      end
    end
    """)
  end

  @tag subject: "Axonn.Engine.RoleOptions/flat-option-refuses-build"
  test "a flat option refuses the build" do
    error = assert_raise Spark.Error.DslError, fn -> compile("judges: true") end
    assert Exception.message(error) =~ "judges"
    assert Exception.message(error) =~ "escalation"
  end

  @tag subject: "Axonn.Engine.RoleOptions/option-under-wrong-concern-refuses"
  test "an option under the wrong concern refuses the build" do
    error = assert_raise Spark.Error.DslError, fn -> compile("prompt: [judges: true]") end
    assert Exception.message(error) =~ "judges"
    assert Exception.message(error) =~ "escalation"
  end
end
