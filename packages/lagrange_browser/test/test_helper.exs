ExUnit.start(exclude: [:integration_docker])

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
