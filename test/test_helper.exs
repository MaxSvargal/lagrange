Application.put_env(:payment_providers, :req_options, plug: PaymentProviders.Fake)
ExUnit.start(exclude: [:live])
