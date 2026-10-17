import Config

import_config "../../axonn_engine/config/config.exs"
import_config "../../axonn_platform/config/config.exs"

config :axonn_model_access, ash_domains: [Axonn.ModelAccess]

if config_env() == :test do
  config :ash_sandbox, AshSandbox.EncryptedSecret,
    key: "i6Sg1FnEGhBjbEhsbJeNTwnKJdFIab25N8B1g3bpYnI="

  config :axonn_engine, Axonn.Engine,
    harness: Axonn.ModelAccess.EngineHarness,
    models: Axonn.ModelAccess.EngineModels
end

if config_env() == :test do
  config :axonn_model_access, Axonn.ModelAccess.Backend.DelegatedCli,
    interrupt_grace_ms: 300,
    exit_grace_ms: 300

  config :axonn_engine, Axonn.Engine.Runtime, stop_grace_ms: 1_000

  config :axonn_model_access, Axonn.ModelAccess.Pins,
    model: "claude-sonnet-5-5",
    effort: "medium",
    fallback_model: nil

  config :axonn_engine, Axonn.Engine.Profiles.Defaults, fast_model: "claude-haiku-4-5-20251001"

  config :axonn_model_access, Axonn.ModelAccess.Images.Gemini,
    api_key: nil,
    req_options: [plug: {Req.Test, Axonn.ModelAccess.Images.Gemini}, retry: false]
end
