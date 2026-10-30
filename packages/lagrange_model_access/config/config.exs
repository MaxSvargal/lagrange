import Config

import_config "../../lagrange_engine/config/config.exs"
import_config "../../lagrange_platform/config/config.exs"

config :lagrange_model_access, ash_domains: [Lagrange.ModelAccess]

if config_env() == :test do
  config :lagrange_observability, ash_domains: [Lagrange.Observability]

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
    model: "claude-sonnet-5-5",
    effort: "medium",
    fallback_model: nil

  config :lagrange_engine, Lagrange.Engine.Profiles.Defaults,
    fast_model: "claude-haiku-4-5-20251001"

  config :lagrange_model_access, Lagrange.ModelAccess.Images.Gemini,
    api_key: nil,
    req_options: [plug: {Req.Test, Lagrange.ModelAccess.Images.Gemini}, retry: false]

  config :lagrange_model_access, Lagrange.ModelAccess.Transcription.OpenAI,
    api_key: nil,
    req_options: [plug: {Req.Test, LagrangeMedia.Providers.OpenAI}, retry: false]
end
