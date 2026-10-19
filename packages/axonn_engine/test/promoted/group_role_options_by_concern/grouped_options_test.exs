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
end
