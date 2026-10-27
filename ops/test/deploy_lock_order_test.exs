defmodule Ops.DeployLockOrderTest do
  use ExUnit.Case, async: true

  @deploy Path.expand("../host/deploy.sh", __DIR__)

  describe "deployment/FR-081/S1: a second deploy is refused before it builds" do
    test "the host half takes the deploy lock before the first build step" do
      script = File.read!(@deploy)

      {lock, _} = :binary.match(script, "deploy_begin \"$HOST_SHA\"")
      {build, _} = :binary.match(script, "systemd-run --scope")
      {cutover, _} = :binary.match(script, "release.sh\" activate")

      assert lock < build
      assert lock < cutover
    end
  end
end
