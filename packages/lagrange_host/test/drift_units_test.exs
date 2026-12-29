defmodule LagrangeHost.DriftUnitsTest do
  @moduledoc "`deployment/FR-290`: a move of the build tree starts the drift check."
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "drift")

  @tag scenario: "deployment/FR-290/S1"
  test "a path unit watches the build tree's HEAD and starts the drift service" do
    unit = File.read!(Path.join(@role, "templates/lagrange-drift.path.j2"))
    assert unit =~ "PathChanged={{ lagrange_drift_tree }}/.git/HEAD"
    assert unit =~ "PathChanged={{ lagrange_drift_tree }}/deps/lagrange/.git/HEAD"
    assert unit =~ "Unit={{ lagrange_drift_unit }}.service"

    tasks = YamlElixir.read_from_file!(Path.join(@role, "tasks/units.yml"))
    assert Enum.any?(tasks, &(&1["loop"] == ["service", "timer", "path"]))

    assert Enum.any?(
             tasks,
             &(get_in(&1, ["ansible.builtin.systemd_service", "name"]) ==
                 "{{ lagrange_drift_unit }}.path")
           )
  end
end
