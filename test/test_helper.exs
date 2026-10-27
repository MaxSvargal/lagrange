Application.put_env(:lagrange_payments, :req_options, plug: LagrangePayments.Fake)
ExUnit.start(exclude: [:live])

Gatehouse.Tests.Recorder.attach()

if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
