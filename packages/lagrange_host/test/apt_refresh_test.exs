defmodule LagrangeHost.AptRefreshTest do
  @moduledoc "`deployment/FR-306`: an apt refresh in a host role warns when a source does not answer, and installing never refreshes."
  use ExUnit.Case, async: true

  @roles LagrangeHost.package_roles()

  defp flatten(tasks) when is_list(tasks), do: Enum.flat_map(tasks, &flatten/1)

  defp flatten(%{"block" => block} = task) do
    [task | flatten(block) ++ flatten(task["rescue"] || []) ++ flatten(task["always"] || [])]
  end

  defp flatten(task), do: [task]

  defp apt_tasks do
    for file <- Path.wildcard(Path.join(@roles, "*/tasks/*.yml")),
        tasks = YamlElixir.read_from_file!(file),
        is_list(tasks),
        task <- flatten(tasks),
        is_map(task["ansible.builtin.apt"]),
        do: {file, task}
  end

  defp refreshes,
    do: Enum.filter(apt_tasks(), fn {_, t} -> t["ansible.builtin.apt"]["update_cache"] end)

  @tag scenario: "deployment/FR-306/S1"
  test "no task that names packages refreshes the index" do
    assert refreshes() != []

    offenders =
      for {file, t} <- refreshes(), t["ansible.builtin.apt"]["name"], do: {file, t["name"]}

    assert offenders == []
  end

  @tag scenario: "deployment/FR-306/S2"
  test "each refresh ignores its error and a following task warns when it failed" do
    all = apt_tasks() |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    for {file, t} <- refreshes() do
      assert t["ignore_errors"] == true, "#{file}: #{t["name"]} must ignore its error"
      var = t["register"]
      assert is_binary(var), "#{file}: #{t["name"]} must register its result"

      warned =
        for other <- all,
            task <- other |> YamlElixir.read_from_file!() |> flatten(),
            task["ansible.builtin.debug"],
            task["when"] == "#{var} is failed",
            do: task

      assert [_] = warned, "#{file}: #{t["name"]} needs one warning task"
      assert hd(warned)["ansible.builtin.debug"]["msg"] =~ "WARNING"
    end
  end
end
