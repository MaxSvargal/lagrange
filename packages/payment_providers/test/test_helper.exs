gatehouse = Path.expand("../../../_build/test/lib/gatehouse/ebin", __DIR__)

if System.get_env("GATEHOUSE_TEST_PASSES") && File.dir?(gatehouse) do
  Code.prepend_path(gatehouse)
  Gatehouse.Tests.Recorder.attach()
end

Application.put_env(:payment_providers, :req_options, plug: PaymentProviders.Fake)
ExUnit.start(exclude: [:live])
