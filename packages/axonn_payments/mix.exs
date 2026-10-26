defmodule AxonnPayments.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :axonn_payments,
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
        AxonnPayments,
        AxonnPayments.Money,
        AxonnPayments.Notification,
        AxonnPayments.Webhook,
        AxonnPayments.Key,
        AxonnPayments.BodyReader,
        AxonnPayments.RemoteIp
      ],
      Subscriptions: [AxonnPayments.Renewal, AxonnPayments.Period, AxonnPayments.Proration],
      Providers: [
        AxonnPayments.Provider,
        AxonnPayments.OrderNumbers,
        AxonnPayments.Stripe,
        ~r/^AxonnPayments\.Providers\./
      ],
      Testing: [AxonnPayments.Fake, AxonnPayments.Clock, AxonnPayments.Config]
    ]
  end

  defp deps do
    [
      {:boundary, "~> 0.10", runtime: false},
      {:gatehouse, path: "../gatehouse", only: :test},
      {:axonn_test_kit, path: "../axonn_test_kit", only: :test},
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
    if File.exists?(Path.expand("../axonn_gen/mix.exs", __DIR__)),
      do: {:axonn_gen, path: "../axonn_gen", runtime: false, optional: true},
      else: {:axonn_gen, "~> 1.0", organization: "axonn", runtime: false, optional: true}
  end
end
