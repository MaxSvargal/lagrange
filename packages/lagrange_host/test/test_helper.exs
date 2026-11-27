Gatehouse.Tests.Recorder.attach()

timeout =
  if :local_play in ExUnit.configuration()[:include], do: :timer.minutes(5), else: 180_000

ExUnit.start(exclude: [:integration_docker, :local_play], timeout: timeout)
