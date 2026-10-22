Application.put_env(:axonn_ai, :req_options, plug: AxonnAi.Fake)
ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
