Mix.shell(Mix.Shell.Process)
Gatehouse.Tests.Recorder.attach()
ExUnit.start(exclude: [:integration_docker])
