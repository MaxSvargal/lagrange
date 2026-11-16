# guards: a read-only command of the loop host role (one that never changes, `changed_when: false`, and registers its answer) runs in `--check` too, so the tasks that read its answer see the engine's real state in a dry run (deployment/FR-096/S4)
defmodule LagrangeHost.LoopHostCheckReadsTest do
  use ExUnit.Case, async: true

  @tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks")
  @commands ~w(ansible.builtin.command ansible.builtin.shell command shell)

  defp read_only_commands(file) do
    for task <- YamlElixir.read_from_file!(file),
        is_map(task),
        Enum.any?(@commands, &Map.has_key?(task, &1)),
        task["changed_when"] == false,
        Map.has_key?(task, "register") do
      {Path.basename(file), task["name"], task["check_mode"]}
    end
  end

  test "every read-only registered command in the loop host tasks sets check_mode: false" do
    reads = Path.wildcard(Path.join(@tasks, "*.yml")) |> Enum.flat_map(&read_only_commands/1)

    assert Enum.any?(reads, &match?({"docker_account.yml", "The account's passwd entry", _}, &1))
    assert for({file, name, mode} <- reads, mode != false, do: {file, name}) == []
  end
end
