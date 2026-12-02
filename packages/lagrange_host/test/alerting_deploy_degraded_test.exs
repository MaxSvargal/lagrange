defmodule LagrangeHost.AlertingDeployDegradedTest do
  @moduledoc "`deployment/FR-224`: a degraded row in `deploys.log` raises `deploy.degraded`."
  use ExUnit.Case, async: true

  @alert_tests Path.join(LagrangeHost.package_roles(), "alerting/tests")

  defp graders(pattern) do
    System.cmd(
      "python3",
      ["-m", "unittest", "discover", "-s", @alert_tests, "-k", pattern],
      env: [{"PYTHONDONTWRITEBYTECODE", "1"}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-224/S1" do
    @describetag scenario: "deployment/FR-224/S1"

    @tag subject: "deployment/FR-224/S1"
    test "a switch step that failed its probe fires naming the sha and the gateway unit" do
      assert {out, 0} = graders("DeployDegraded.test_s1")
      assert out =~ "Ran 1 test"
    end
  end

  describe "deployment/FR-224/S2" do
    @describetag scenario: "deployment/FR-224/S2"

    @tag subject: "deployment/FR-224/S2"
    test "a cutover with no sandbox launch fires naming the sha and the probe unit" do
      assert {out, 0} = graders("DeployDegraded.test_s2")
      assert out =~ "Ran 1 test"
    end
  end

  describe "deployment/FR-224/S3" do
    @describetag scenario: "deployment/FR-224/S3"

    @tag subject: "deployment/FR-224/S3"
    test "a later good row resolves the alert" do
      assert {out, 0} = graders("DeployDegraded.test_s3")
      assert out =~ "Ran 1 test"
    end
  end

  describe "deployment/FR-224/S4" do
    @describetag scenario: "deployment/FR-224/S4"

    @tag subject: "deployment/FR-224/S4"
    test "an ok, failed or gateway row and a missing log fire nothing" do
      assert {out, 0} = graders("DeployDegraded.test_s4")
      assert out =~ "Ran 2 tests"
    end
  end
end
