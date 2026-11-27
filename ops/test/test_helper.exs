Mix.shell(Mix.Shell.Process)
Gatehouse.Tests.Recorder.attach()

cli =
  for :integration_cli = tag <-
        LagrangeTestKit.exclusions([tiers: [:integration_cli]], System.get_env()),
      do: tag

ExUnit.start(exclude: [:integration_docker | cli], timeout: 180_000)
