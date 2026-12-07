# every provider of the package passes the contract suite over recorded answers
for provider <- [
      PaymentProviders.Providers.Stripe,
      PaymentProviders.Providers.YooKassa,
      PaymentProviders.Providers.AmeriaBank,
      PaymentProviders.Providers.Fake
    ] do
  defmodule Module.concat(PaymentProviders.ProviderCaseTest, List.last(Module.split(provider))) do
    use PaymentProviders.ProviderCase,
      provider: provider,
      fixtures: PaymentProviders.ProviderCase.fixtures(provider)
  end
end
