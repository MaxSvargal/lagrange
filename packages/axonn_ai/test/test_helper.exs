Application.put_env(:axonn_ai, :req_options, plug: AxonnAi.Fake)
ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
