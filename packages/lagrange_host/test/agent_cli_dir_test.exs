defmodule LagrangeHost.AgentCliDirTest do
  @moduledoc "The serving account installs the Claude CLI into the agent CLI directory the platform makes."
  use ExUnit.Case, async: true

  @platform Path.join(LagrangeHost.package_roles(), "platform/tasks/agent_cli.yml")

  test "the agent CLI bin directory belongs to the serving account that runs npm install" do
    {:ok, tasks} = YamlElixir.read_from_file(@platform)

    dir =
      Enum.find_value(tasks, fn task ->
        file = task["ansible.builtin.file"]

        if file && String.ends_with?(file["path"], "/bin") && file["state"] == "directory",
          do: file
      end)

    assert dir["owner"] == "{{ lagrange_accounts.serve.name }}"
    assert dir["group"] == "{{ lagrange_accounts.serve.name }}"
  end
end
