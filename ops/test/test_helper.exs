Mix.shell(Mix.Shell.Process)
Gatehouse.Tests.Recorder.attach()

# A turn a test takes reads the Docker disk it sets, never the VM's: a VM short
# of disk, or a probe that stalls, would fail or hold a test that is not about
# the disk (`testing/FR-945`).
Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})

cli =
  for :integration_cli = tag <-
        LagrangeTestKit.exclusions([tiers: [:integration_cli]], System.get_env()),
      do: tag

ExUnit.start(exclude: [:integration_docker | cli], timeout: 180_000)
