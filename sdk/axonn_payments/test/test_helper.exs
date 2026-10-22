Application.put_env(:axonn_payments, :req_options, plug: AxonnPayments.Fake)
ExUnit.start()

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("AXONN_MUTANT"), do: Code.require_file(mutant)
