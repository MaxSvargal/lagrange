Application.put_env(:axonn_payments, :req_options, plug: AxonnPayments.Fake)
ExUnit.start(exclude: [:live])

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
