Application.put_env(:lagrange_ai, :req_options, plug: LagrangeAi.Fake)
ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
