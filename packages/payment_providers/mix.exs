defmodule PaymentProviders.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :payment_providers,
      version: @version,
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Hosted checkout, refunds and saved-method charges through Stripe, YooKassa, AmeriaBank and Tochka Bank, with a fake provider and a contract suite for providers.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md CHANGELOG.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        source_ref: "v#{@version}",
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        extras: ["README.md", "CHANGELOG.md", "usage-rules.md"],
        groups_for_modules: groups()
      ]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto, :public_key, :xmerl]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp groups do
    [
      Payments: [
        PaymentProviders.Money,
        PaymentProviders.Notification,
        PaymentProviders.Webhook,
        PaymentProviders.Key,
        PaymentProviders.BodyReader
      ],
      Subscriptions: [
        PaymentProviders.Renewal,
        PaymentProviders.Period,
        PaymentProviders.Proration
      ],
      Providers: [
        PaymentProviders.Provider,
        PaymentProviders.OrderNumbers,
        PaymentProviders.Stripe,
        ~r/^PaymentProviders\.Providers\./
      ],
      Testing: [PaymentProviders.Fake, PaymentProviders.Clock, PaymentProviders.Config]
    ]
  end

  defp deps do
    [
      {:req, "~> 0.5"},
      {:plug, "~> 1.15"},
      {:jason, "~> 1.4"},
      {:decimal, "~> 2.0 or ~> 3.0"},
      {:stream_data, "~> 1.1", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end
end
