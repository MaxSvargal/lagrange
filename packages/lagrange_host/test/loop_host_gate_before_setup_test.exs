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

  @tag scenario: "deployment/FR-12243/S3"
  test "the settings that need no build are applied before the setup" do
    tasks = YamlElixir.read_from_file!(Path.join(Path.dirname(@checkouts), "main.yml"))

    at = fn file ->
      Enum.find_index(tasks, fn task ->
        file in [
          task["ansible.builtin.import_tasks"],
          task["ansible.builtin.include_tasks"]["file"],
          task["ansible.builtin.copy"]["src"]
        ]
      end)
    end

    for file <-
          ~w(verdicts.yml io_scheduler.yml logind_sessions.yml pool_sudoers.yml lagrange-busy-wait.sh) do
      assert at.(file) < at.("checkouts.yml"), "#{file} waits for the setup"
    end
  end
end
