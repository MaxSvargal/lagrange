defmodule LagrangePayments.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_payments,
      version: @version,
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      compilers: [:boundary | Mix.compilers()],
      deps: deps(),
      lockfile: lockfile(),
      description:
        "Orders and subscription charges paid through Stripe, YooKassa or AmeriaBank: a payment " <>
          "counts only once the payment fetched from its provider confirms it.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        filter_modules: fn _module, meta -> meta[:tier] != :internal end,
        extras: ["README.md", "usage-rules.md"],
        groups_for_modules: groups()
      ]
    ]
  end

  def application, do: [extra_applications: [:logger, :crypto, :xmerl]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp groups do
    [
      Extension: &(&1[:tier] == :extension),
      Payments: [
        LagrangePayments,
        LagrangePayments.Money,
        LagrangePayments.Notification,
        LagrangePayments.Webhook,
        LagrangePayments.Key,
        LagrangePayments.BodyReader,
        LagrangePayments.RemoteIp
      ],
      Subscriptions: [
        LagrangePayments.Renewal,
        LagrangePayments.Period,
        LagrangePayments.Proration
      ],
      Providers: [
        LagrangePayments.Provider,
        LagrangePayments.OrderNumbers,
        LagrangePayments.Stripe,
        ~r/^LagrangePayments\.Providers\./
      ],
      Testing: [LagrangePayments.Fake, LagrangePayments.Clock, LagrangePayments.Config]
    ]
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:gatehouse, path: "../gatehouse", only: :test},
      {:lagrange_test_kit, path: "../lagrange_test_kit", only: :test, optional: true},
      {:req, "~> 0.5"},
      {:plug, "~> 1.15"},
      {:jason, "~> 1.4"},
      {:decimal, "~> 2.0 or ~> 3.0"},
      {:igniter, "~> 0.6", optional: true},
      kit(),
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp kit do
    if File.exists?(Path.expand("../lagrange_gen/mix.exs", __DIR__)),
      do: {:lagrange_gen, path: "../lagrange_gen", runtime: false, optional: true},
      else: {:lagrange_gen, "~> 1.0", organization: "axonn", runtime: false, optional: true}
  end
end
