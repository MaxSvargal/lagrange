defmodule LagrangeWebKit.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :lagrange_web_kit,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary, :phoenix_live_view] ++ Mix.compilers(),
      start_permanent: false,
      deps: deps(),
      aliases: [
        test: "test --no-start",
        cheat_sheets: ["spark.cheat_sheets --extensions LagrangeWeb.Screen.Dsl"]
      ],
      lockfile: lockfile(),
      deps_path: deps_path(),
      build_path: build_path(),
      gettext: [write_reference_line_numbers: false, sort_by_msgid: :case_sensitive],
      description:
        "The web framework a Lagrange product mounts: studio shell, sign-in, organizations, plugs and live hooks, downloads and the passkey ceremony JS.",
      package: [
        licenses: ["MIT"],
        links: %{},
        files: ~w(lib priv assets/js mix.exs README.md usage-rules.md LICENSE)
      ],
      docs: [
        main: "readme",
        extras: ["README.md"],
        filter_modules: fn _module, meta -> meta[:tier] in [:public, :extension] end,
        groups_for_modules: [Extension: &(&1[:tier] == :extension)]
      ]
    ]
  end

  def application,
    do: [
      extra_applications: [:logger],
      env: [lagrange_extensions: [default: [LagrangeWeb.Extension]]]
    ]

  defp elixirc_paths(:test), do: ["lib", "test/support", "dev/mix_tasks"]
  defp elixirc_paths(:dev), do: ["lib", "dev/mix_tasks"]
  defp elixirc_paths(_env), do: ["lib"]

  defp lockfile do
    umbrella = Path.expand("../../mix.lock", __DIR__)
    if File.regular?(umbrella), do: umbrella, else: "mix.lock"
  end

  defp deps_path do
    umbrella = Path.expand("../../deps", __DIR__)
    if File.dir?(umbrella), do: umbrella, else: "deps"
  end

  defp build_path do
    if File.dir?(Path.expand("../../deps", __DIR__)),
      do: "_build",
      else: Path.expand("../../../../_build/lagrange_web_kit", __DIR__)
  end

  defp deps do
    [
      {:gatehouse, path: "../../packages/gatehouse", only: :test},
      {:lagrange_test_kit, path: "../../packages/lagrange_test_kit", only: :test},
      {:lagrange_resource, path: "../lagrange_resource", env: Mix.env()},
      {:lagrange_engine, path: "../lagrange_engine", env: Mix.env()},
      {:lagrange_kernel, path: "../lagrange_kernel", env: Mix.env()},
      {:lagrange_billing, path: "../lagrange_billing", env: Mix.env()},
      {:lagrange_storage, path: "../lagrange_storage", env: Mix.env()},
      {:plug, "~> 1.15"},
      {:phoenix, "~> 1.8.7"},
      {:phoenix_ecto, "~> 4.5"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_view, "~> 1.2"},
      {:live_optimistic, path: "../live_optimistic", env: Mix.env()},
      {:ash, "~> 3.0"},
      {:ash_json_api, "~> 1.4"},
      {:open_api_spex, "~> 3.16"},
      {:ash_authentication, "~> 4.0"},
      {:ash_authentication_phoenix, "~> 2.0"},
      # A pre-1.0 package pins `~> <major>.<minor>`, at the admin kit's pins.
      {:backpex, "~> 0.20.0"},
      {:ash_backpex, "~> 0.2.0"},
      {:assent, "~> 0.3.2", override: true},
      {:ecto_sql, "~> 3.13"},
      {:gettext, "~> 1.0"},
      {:hammer, "~> 7.0"},
      {:jason, "~> 1.2"},
      {:mdex, "~> 0.13"},
      {:telemetry_metrics, "~> 1.0"},
      {:tw_merge, "~> 0.1"},
      {:boundary, "~> 0.10", runtime: false},
      {:lucide,
       github: "lucide-icons/lucide",
       tag: "1.48.0",
       sparse: "icons",
       app: false,
       compile: false,
       depth: 1},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:stream_data, "~> 1.0"}
    ]
  end
end
