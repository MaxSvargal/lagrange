defmodule LagrangeHost.ProductPathsTest do
  @moduledoc "`deployment/FR-093/S2`: the host tasks and scripts take their paths from the product."
  use ExUnit.Case, async: true

  @lock Path.join(LagrangeHost.priv(), "bin/deploy-lock.sh")

  describe "deployment/FR-093/S2" do
    @describetag scenario: "deployment/FR-093/S2"

    @tag subject: "deployment/FR-093/S2"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a rollback for reelsberry runs reelsberry's deploy script", %{tmp_dir: root} do
      File.mkdir_p!(Path.join(root, "ops/host"))
      File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "reelsberry"}))
      config = LagrangeHost.load(root)
      File.touch!(Path.join(root, "ops/host/deploy.sh"))

      assert LagrangeHost.host_command(config, :rollback, root) ==
               ["sudo", "-n", "/opt/reelsberry/build/ops/host/deploy.sh", "--rollback"]

      assert LagrangeHost.host_command(config, :status) == [
               "sudo",
               "/usr/local/bin/lagrange-status"
             ]
    end

    @tag subject: "deployment/FR-093/S2"
    test "the deploy lock and log are the product's" do
      {out, 0} =
        System.cmd(
          "bash",
          ["-c", ~s(. "$0"; echo "$DEPLOY_LOCK $DEPLOY_LOG $DEPLOY_OUTCOME"), @lock],
          env: [{"LAGRANGE_PRODUCT", "reelsberry"}]
        )

      assert out ==
               "/var/lib/lagrange/reelsberry/deploy/deploy.lock /var/lib/lagrange/reelsberry/deploy/deploys.log /var/lib/lagrange/reelsberry/deploy/deploy.outcome\n"
    end
  end
end
