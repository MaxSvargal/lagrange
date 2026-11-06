defmodule LagrangeHost.BasePackagesTest do
  @moduledoc "The base role's apt task installs what the platform runs on the host (`deployment/FR-033`)."
  use ExUnit.Case, async: true

  @role Path.join(LagrangeHost.package_roles(), "base")

  defp apt_task_packages do
    defaults = YamlElixir.read_from_file!(Path.join(@role, "defaults/main.yml"))

    [name] =
      for %{"ansible.builtin.apt" => %{"name" => name}} <-
            YamlElixir.read_from_file!(Path.join(@role, "tasks/base_packages.yml")),
          do: name

    [_, var] = Regex.run(~r/^\{\{\s*(\w+)\s*\}\}$/, name)
    Map.fetch!(defaults, var)
  end

  test "deployment/FR-033: the apt task installs inotify-tools, which a file watcher on the host runs" do
    assert "inotify-tools" in apt_task_packages()
  end
end
