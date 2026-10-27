import Config

import_config "../../lagrange_model_access/config/config.exs"

config :lagrange_observability, ash_domains: [Lagrange.Observability]

if config_env() == :test and Mix.Project.config()[:app] == :lagrange_admin_kit do
  config :lagrange_admin_kit, endpoint: LagrangeAdminKit.TestEndpoint
  config :axonn_web, LagrangeWeb, endpoint: LagrangeAdminKit.TestEndpoint
  config :phoenix, :json_library, Jason

  config :lagrange_admin_kit, LagrangeAdminKit.TestEndpoint,
    url: [host: "admin.axonn.test", port: 443, scheme: "https"],
    secret_key_base: "kit-test-secret-key-base-kit-test-secret-key-base-kit-test-secret-key",
    server: false,
    render_errors: [
      formats: [html: LagrangeAdminWeb.ErrorHTML, json: LagrangeAdminWeb.ErrorJSON],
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
    check_origin: {LagrangeWebKit.Origin, :same_origin?, [LagrangeAdminKit.TestEndpoint]}

  config :lagrange_admin_kit, LagrangeAdminKit.TestStudio,
    url: [host: "studio.axonn.test", port: 443, scheme: "https"]

  config :lagrange_admin_kit, LagrangeAdminKit.TestGallery,
    url: [host: "gallery.axonn.test", port: 443, scheme: "https"]

  config :backpex,
    pubsub_server: Axonn.PubSub,
    translator_function: {LagrangeAdminWeb.CoreComponents, :translate_backpex},
    error_translator_function: {LagrangeAdminWeb.CoreComponents, :translate_error}

  config :lagrange_platform, :operator_password_auth?, true

  config :lagrange_platform, Lagrange.Platform, pubsub: Axonn.PubSub

  config :lagrange_engine, Lagrange.Engine,
    pubsub: Lagrange.Platform.PubSub,
    store: Lagrange.Platform.Ports.Store,
    workspace: Lagrange.Platform.Ports.Workspace,
    tenants: Lagrange.Platform.Ports.Tenants,
    meter: Lagrange.Platform.Ports.Meter,
    resources: [
      project: Lagrange.Engine.HostProject,
      project_table: "hosting_projects",
      consumption_table: "consumption_records",
      consumption: Lagrange.Metering.ConsumptionRecord
    ]

  config :lagrange_platform, Lagrange.TestKit.Context,
    names: [operator: {[], {LagrangeAdminWeb.OperatorEnrollment, :context_operator}}]
end
