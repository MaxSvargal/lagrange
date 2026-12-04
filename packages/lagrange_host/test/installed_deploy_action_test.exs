defmodule LagrangeHost.InstalledDeployActionTest do
  @moduledoc "A host action runs the installed `deploy.sh` (`deployment/FR-1516`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @installed "/usr/local/lib/lagrange/demo/bin/deploy.sh"

  @tag scenario: "deployment/FR-1516/S1"
  test "deploy and rollback run the installed script for the product", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo", settle: 0}))
    config = LagrangeHost.load(root)

    for {action, flag} <- [deploy: "--host", rollback: "--rollback"] do
      command = LagrangeHost.host_command(config, action, root)
      [script, ^flag] = Enum.take(command, -2)

      assert "LAGRANGE_PRODUCT=demo" in command
      assert script == @installed
    end

    assert LagrangeHost.workstation_script(config, root, "graders.sh") ==
             {Path.join(LagrangeHost.priv(), "bin/graders.sh"), [{"LAGRANGE_PRODUCT", "demo"}]}
  end
end
