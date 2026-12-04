defmodule Lagrange.ModelAccess.Extension do
  @moduledoc "Model access as a product registers it (`platform/FR-072`)."
  @moduledoc tier: :public
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def children(_options), do: [Lagrange.ModelAccess.Supervisor]

  @impl Lagrange.Extension
  def setup_steps do
    [
      {"seed_plan_caps",
       fn ->
         {:ok, report} =
           Lagrange.Platform.Release.with_repo(
             [:ash, :ecto_sql],
             &Lagrange.ModelAccess.Seed.run/0
           )

         {:ok,
          "created: #{fmt(report.created)}; kept: #{fmt(report.kept)}; " <>
            "layers: #{length(report.layers)}; image models: #{fmt(report.image_models)}"}
       end}
    ]
  end

  defp fmt(names), do: Lagrange.Platform.Release.fmt(names)

  # ⚠️ A suite's credential key: fixed so every developer's fixtures decrypt, and
  # never a host's, since a release reads SANDBOX_CREDENTIAL_KEY.
  @suite_credential_key "i6Sg1FnEGhBjbEhsbJeNTwnKJdFIab25N8B1g3bpYnI="

  @impl Lagrange.Extension
  def suite,
    do: [
      config: [
        {:lagrange_model_access, :resume_interrupted_steps?, false},
        {:ash_sandbox, AshSandbox.EncryptedSecret, [key: @suite_credential_key]}
      ]
    ]

  @impl Lagrange.Extension
  def config_keys,
    do: [
      {:ash_sandbox, AshSandbox.EncryptedSecret,
       [
         key: [
           type: :string,
           variable: "SANDBOX_CREDENTIAL_KEY",
           required_in: [:prod],
           example: Base.encode64(<<0::256>>)
         ]
       ]},
      {:lagrange_engine, Lagrange.Engine,
       [
         store: [type: :atom, default: Lagrange.Platform.Ports.Store],
         workspace: [type: :atom, default: Lagrange.Platform.Ports.Workspace],
         tenants: [type: :atom, default: Lagrange.Platform.Ports.Tenants],
         meter: [type: :atom, default: Lagrange.Platform.Ports.Meter],
         harness: [type: :atom, default: Lagrange.ModelAccess.EngineHarness],
         models: [type: :atom, default: Lagrange.ModelAccess.EngineModels]
       ]},
      {:lagrange_model_access, Lagrange.ModelAccess.Api,
       [api_key: [type: :string, variable: "ANTHROPIC_API_KEY"]]},
      {:lagrange_model_access, Lagrange.ModelAccess.Images.Gemini,
       [api_key: [type: :string, variable: "GEMINI_API_KEY"]]},
      {:lagrange_model_access, Lagrange.ModelAccess.Transcription.OpenAI,
       [
         api_key: [
           type: {:or, [:string, nil]},
           variable: "LAGRANGE_AI_OPENAI_KEY",
           former: ["<APP>_AI_OPENAI_KEY"]
         ]
       ]},
      {:lagrange_engine, Lagrange.Engine.Roles.Model,
       [
         delegated_driver: [
           type: {:or, [:atom, nil]},
           variable: "LAGRANGE_DELEGATED_DRIVER",
           former: ["<APP>_DELEGATED_DRIVER"],
           parse: &if(&1 == "cli", do: Lagrange.ModelAccess.Cli)
         ]
       ]}
    ]

  @impl Lagrange.Extension
  def boot_checks,
    do: [
      credential_key: &credential_key/0,
      region_map: &Lagrange.ModelAccess.Providers.check_regions/0,
      media_filter: &Lagrange.ModelAccess.Media.check_filter/0,
      unpriced_price: &unpriced_price/0,
      mcp_servers: &mcp_servers/0
    ]

  @impl Lagrange.Extension
  def ash_domains, do: [Lagrange.ModelAccess]

  @impl Lagrange.Extension
  def migrations_path, do: Application.app_dir(:lagrange_model_access, "priv/repo/migrations")

  defp mcp_servers do
    Lagrange.ModelAccess.Cli.Servers.check()
  rescue
    _no_registry -> :ok
  end

  defp unpriced_price do
    case Lagrange.ModelAccess.Config.unpriced_price() do
      {:malformed, value} ->
        {:warn,
         "OPENAI_COMPATIBLE_USD_PER_MTOK #{inspect(String.slice(value, 0, 40))} is not " <>
           "\"<input>,<output>\", two non-negative USD per million tokens such as \"0.5,1.5\"; " <>
           "calls to models the catalog does not price will be estimated"}

      _unset_or_priced ->
        :ok
    end
  end

  defp credential_key do
    AshSandbox.EncryptedSecret.warm()
  rescue
    error in ArgumentError ->
      {:error,
       "#{Exception.message(error)}. Set SANDBOX_CREDENTIAL_KEY to the output of `openssl rand -base64 32`."}
  end
end
