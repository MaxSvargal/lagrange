defmodule LagrangeHost.HostDeployTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  describe "deployment/FR-081/S2: the workstation keeps the deploy's output" do
    test "a failing deploy leaves its whole output in a log named by time and commit", %{
      tmp_dir: dir
    } do
      script = Path.join(dir, "deploy.sh")
      File.write!(script, "#!/bin/sh\necho building\necho 'boom' >&2\nexit 3\n")
      File.chmod!(script, 0o755)

      log = LagrangeHost.Deploy.log_path("abc123", ~U[2026-10-27 09:08:07Z], dir)
      assert log == Path.join(dir, "deploys/20261027T090807Z-abc123.log")

      ExUnit.CaptureIO.capture_io(fn ->
        assert 3 = LagrangeHost.Deploy.tee(script, ["--push", "max@h"], log)
      end)

      assert File.read!(log) == "building\nboom\n"
    end

    test "a guest's deploy hands its product name to the script", %{tmp_dir: dir} do
      script = Path.join(dir, "deploy.sh")
      File.write!(script, "#!/bin/sh\necho \"product $LAGRANGE_PRODUCT\"\n")
      File.chmod!(script, 0o755)
      log = Path.join(dir, "deploy.log")

      ExUnit.CaptureIO.capture_io(fn ->
        assert 0 = LagrangeHost.Deploy.tee(script, [], log, env: [{"LAGRANGE_PRODUCT", "shop"}])
      end)

      assert File.read!(log) == "product shop\n"
    end
  end
end
