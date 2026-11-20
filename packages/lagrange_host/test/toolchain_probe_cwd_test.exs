# protects: the toolchain probe runs each pinned executable from /, so an account that cannot read the ansible user's home boots the BEAM (deployment/FR-456)
defmodule LagrangeHost.ToolchainProbeCwdTest do
  use ExUnit.Case, async: true

  @links Path.join(LagrangeHost.package_roles(), "toolchain/tasks/links.yml")

  @tag scenario: "deployment/FR-456/S1"
  test "the probe runs from the root directory" do
    [probe] =
      for %{"name" => "Each account runs each pinned executable" <> _} = task <-
            YamlElixir.read_all_from_file!(@links) |> List.flatten(),
          do: task

    assert probe["ansible.builtin.command"]["chdir"] == "/"
  end
end
