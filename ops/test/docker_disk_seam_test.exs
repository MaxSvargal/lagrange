defmodule Ops.DockerDiskSeamTest do
  use ExUnit.Case, async: true

  @moduletag subject: Gatehouse.HeavyRun.DockerDisk

  # protects: testing/FR-945, a heavy run refuses below the Docker VM's free-disk floor

  @moduletag :tmp_dir

  test "a turn taken in this suite reads the probe answer the suite sets, not the VM", %{
    tmp_dir: root
  } do
    assert {:ok, free} = Gatehouse.Config.override(:docker_free_bytes)
    assert free > 3_000_000_000
    assert :ok = Gatehouse.HeavyRun.DockerDisk.check!(root)
  end
end
