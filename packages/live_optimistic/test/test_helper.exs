ExUnit.start(exclude: if(System.get_env("LAGRANGE_BENCHMARK") == "1", do: [], else: [:benchmark]))
Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
