import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_kernel/config/config.exs"
import_config "../../lagrange_billing/config/billing.exs"
import_config "../../lagrange_storage/config/storage.exs"

if config_env() == :test do
  config :ash_sandbox, AshSandbox.EncryptedSecret,
    key: "i6Sg1FnEGhBjbEhsbJeNTwnKJdFIab25N8B1g3bpYnI="

  config :lagrange_engine, Lagrange.Engine,
    harness: Lagrange.ModelAccess.EngineHarness,
    models: Lagrange.ModelAccess.EngineModels
end

if config_env() == :test and Mix.Project.config()[:app] == :lagrange_model_access do
  config :lagrange_engine, Lagrange.Engine.Test,
    glue: Lagrange.ModelAccess.TestSupport.PlatformGlue
end

if config_env() == :test do
  config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli,
    interrupt_grace_ms: 300,
    exit_grace_ms: 300

  config :lagrange_engine, Lagrange.Engine.Runtime, stop_grace_ms: 1_000

  config :lagrange_model_access, Lagrange.ModelAccess.Pins,
    model: "claude-sonnet-5-6",
    effort: "medium",
    fallback_model: nil

  config :lagrange_model_access, Lagrange.ModelAccess.Images.Gemini,
    req_options: [plug: {Req.Test, Lagrange.ModelAccess.Images.Gemini}, retry: false]

  config :lagrange_model_access, Lagrange.ModelAccess.Transcription.OpenAI,
    api_key: nil,
    req_options: [plug: {Req.Test, LagrangeMedia.Providers.OpenAI}, retry: false]
end

# The model-access package's own suite data (`testing/FR-1636`).
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_model_access,
  do: import_config("test.exs")
