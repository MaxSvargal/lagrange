import Config

import_config "../../axonn_model_access/config/config.exs"

config :axonn_observability, ash_domains: [Axonn.Observability]

if config_env() == :test and Mix.Project.config()[:app] == :axonn_admin_kit do
  config :axonn_admin_kit, endpoint: AxonnAdminKit.TestEndpoint
  config :axonn_web, AxonnWeb, endpoint: AxonnAdminKit.TestEndpoint
  config :phoenix, :json_library, Jason

  config :axonn_admin_kit, AxonnAdminKit.TestEndpoint,
    url: [host: "admin.axonn.test", port: 443, scheme: "https"],
    secret_key_base: "kit-test-secret-key-base-kit-test-secret-key-base-kit-test-secret-key",
    server: false,
    render_errors: [
      formats: [html: AxonnAdminWeb.ErrorHTML, json: AxonnAdminWeb.ErrorJSON],
      layout: false
    ],
    pubsub_server: Axonn.PubSub,
    session_options: [
      store: :cookie,
      key: "_axonn_admin_kit_key",
      signing_salt: "kit-test",
      encryption_salt: "kit-test",
      same_site: "Strict",
      secure: true,
      http_only: true
    ],
    live_view: [signing_salt: "kit-test-live"],
    check_origin: {AxonnWebKit.Origin, :same_origin?, [AxonnAdminKit.TestEndpoint]}

  config :axonn_admin_kit, AxonnAdminKit.TestStudio,
    url: [host: "studio.axonn.test", port: 443, scheme: "https"]

  config :axonn_admin_kit, AxonnAdminKit.TestGallery,
    url: [host: "gallery.axonn.test", port: 443, scheme: "https"]

  config :backpex,
    pubsub_server: Axonn.PubSub,
    translator_function: {AxonnAdminWeb.CoreComponents, :translate_backpex},
    error_translator_function: {AxonnAdminWeb.CoreComponents, :translate_error}

  config :axonn_platform, :operator_password_auth?, true

  config :axonn_platform, Axonn.Platform, pubsub: Axonn.PubSub

  config :axonn_engine, Axonn.Engine,
    pubsub: Axonn.Platform.PubSub,
    store: Axonn.Platform.Ports.Store,
    workspace: Axonn.Platform.Ports.Workspace,
    tenants: Axonn.Platform.Ports.Tenants,
    meter: Axonn.Platform.Ports.Meter,
    resources: [
      project: Axonn.Engine.HostProject,
      project_table: "hosting_projects",
      consumption_table: "consumption_records",
      consumption: Axonn.Metering.ConsumptionRecord
    ]

  config :axonn_platform, Axonn.TestKit.Context,
    names: [operator: {[], {AxonnAdminWeb.OperatorEnrollment, :context_operator}}]
end
