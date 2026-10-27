defmodule Lagrange.Promoted.GroupRoleOptionsByConcern.GroupedOptionsTest do
  @moduledoc """
  Promoted out of the archived change group-role-options-by-concern.

  `engine/FR-472/S1` -- the build pipeline declares by concern and reads the same.
  `engine/FR-472/S2` -- a flat option refuses the build.
  `engine/FR-472/S3` -- an option under the wrong concern refuses the build.
  `engine/FR-472/S4` -- an option past the ceiling is caught.
  """
  use ExUnit.Case, async: true

  @tag subject: "Lagrange.Engine.RoleOptions/option-past-ceiling-is-caught"
  test "an option past the ceiling is caught" do
    count = length(Lagrange.Engine.RoleOptions.all())

    assert {:error, message} = Lagrange.Engine.RoleOptions.within_ceiling(count - 1)
    assert message =~ "ops/baselines/role_options.ceiling"
    assert :ok = Lagrange.Engine.RoleOptions.within_ceiling(count)
  end

  defp compile(options) do
    name = "Lagrange.Promoted.GroupRoleOptionsByConcern.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Pipeline.Dsl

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

  @tag subject: "engine/FR-472/S1"
  test "a pipeline declares by concern and reads the same" do
    [{pipeline, _}] =
      compile("""
      tools: [grants: :run],
      escalation: [measured_by: :size, judges: true],
      prompt: [sections: [:project_items], continues_plan: true],
      watch: [suggests_profile: true, droughts: true]
      """)

    read = &Lagrange.Engine.Pipelines.capability(pipeline, :worker, &1)

    assert read.(:grants) == :run
    assert read.(:measured_by) == :size
    assert read.(:judges) == true
    assert read.(:prompt_sections) == [:project_items]
    assert read.(:continues_plan) == true
    assert read.(:suggests_profile) == true
    assert read.(:droughts) == true
  end

  @tag subject: "Lagrange.Engine.RoleOptions/flat-option-refuses-build"
  test "a flat option refuses the build" do
    error = assert_raise Spark.Error.DslError, fn -> compile("judges: true") end
    assert Exception.message(error) =~ "judges"
    assert Exception.message(error) =~ "escalation"
  end

  @tag subject: "Lagrange.Engine.RoleOptions/option-under-wrong-concern-refuses"
  test "an option under the wrong concern refuses the build" do
    error = assert_raise Spark.Error.DslError, fn -> compile("prompt: [judges: true]") end
    assert Exception.message(error) =~ "judges"
    assert Exception.message(error) =~ "escalation"
  end
end
