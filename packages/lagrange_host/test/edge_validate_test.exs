defmodule LagrangeHost.EdgeValidateTest do
  @moduledoc "`deployment/FR-291`: the edge environment and the Caddyfile are validated before they replace the old ones."
  use ExUnit.Case, async: true

  @tasks Path.join(LagrangeHost.package_roles(), "platform/tasks")

  defp tasks(list) when is_list(list),
    do: Enum.flat_map(list, &[&1 | tasks(Map.get(&1, "block", []))])

  defp writer(file, dest) do
    [task] =
      for task <- tasks(YamlElixir.read_from_file!(Path.join(@tasks, file))),
          args = task["ansible.builtin.template"] || task["ansible.builtin.copy"],
          is_map(args) and args["dest"] == dest,
          do: args

    task
  end

  @tag scenario: "deployment/FR-291/S1"
  test "the edge environment and the Caddyfile are validated as candidates" do
    for {file, dest} <- [
          {"caddy.yml", "{{ lagrange_caddy_env }}"},
          {"caddy_sites.yml", "{{ lagrange_caddy_file }}"}
        ] do
      validate = writer(file, dest)["validate"] || ""
      assert validate =~ "caddy validate", "#{file} writes #{dest} unvalidated"
      assert validate =~ "%s", "#{file} validates something other than the candidate"
    end
  end
end
