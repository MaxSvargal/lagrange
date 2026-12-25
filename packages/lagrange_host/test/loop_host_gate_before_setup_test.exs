# protects: deployment/FR-9394, the gate scripts are written before the setup that claims a seat through them
defmodule LagrangeHost.LoopHostGateBeforeSetupTest do
  use ExUnit.Case, async: true

  @checkouts Path.join(LagrangeHost.package_roles(), "loop_host/tasks/checkouts.yml")
  @scripts ~w(lagrange-lane-gate lagrange-mix-seat lagrange-seat-fetch lagrange-killshield)

  @tag scenario: "deployment/FR-9394/S1"
  test "every gate script is written before the loop owner's setup" do
    tasks = YamlElixir.read_from_file!(@checkouts)

    setup =
      Enum.find_index(tasks, &(&1["ansible.builtin.include_tasks"]["file"] == "account.yml"))

    assert setup

    for script <- @scripts do
      written = Enum.find_index(tasks, &(&1["ansible.builtin.copy"]["src"] == script))
      assert written, "#{script} is not written by checkouts.yml"
      assert written < setup, "#{script} is written after the setup"
    end
  end
end
