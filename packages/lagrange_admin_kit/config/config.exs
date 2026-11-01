import Config

import_config "../../lagrange_model_access/config/config.exs"

config :lagrange_observability, ash_domains: [Lagrange.Observability]
config :lagrange_admin_kit, endpoint: LagrangeAdminKit.TestEndpoint
config :lagrange_web_kit, endpoint: LagrangeAdminKit.TestEndpoint

if config_env() == :test and Mix.Project.config()[:app] == :lagrange_admin_kit do
  config :phoenix, :json_library, Jason

  config :lagrange_admin_kit, LagrangeAdminKit.TestEndpoint,
    url: [host: "admin.lagrange.test", port: 443, scheme: "https"],
    secret_key_base: "kit-test-secret-key-base-kit-test-secret-key-base-kit-test-secret-key",
    server: false,
    render_errors: [
      formats: [html: LagrangeAdminWeb.ErrorHTML, json: LagrangeAdminWeb.ErrorJSON],
      layout: false
    ],
    pubsub_server: LagrangeAdminKit.TestPubSub,
    session_options: [
      store: :cookie,
      key: "_lagrange_admin_kit_key",
      signing_salt: "kit-test",
      encryption_salt: "kit-test",
      same_site: "Strict",
      secure: true,
      http_only: true
    ],
    live_view: [signing_salt: "kit-test-live"],
    check_origin: {LagrangeWebKit.Origin, :same_origin?, [LagrangeAdminKit.TestEndpoint]}

  identity_endpoint = [
    url: [host: "localhost"],
    secret_key_base: "kit-test-secret-key-base-kit-test-secret-key-base-kit-test-secret-key",
    server: false,
    render_errors: [
      formats: [html: LagrangeAdminWeb.ErrorHTML, json: LagrangeAdminWeb.ErrorJSON],
      layout: false
    ],
    pubsub_server: LagrangeAdminKit.TestPubSub,
    live_view: [signing_salt: "kit-test-product"]
  ]

  config :lagrange_admin_kit, LagrangeAdminKit.Test.ProductEndpoint, identity_endpoint
  config :lagrange_admin_kit, LagrangeAdminKit.Test.PanelEndpoint, identity_endpoint

  config :lagrange_admin_kit, LagrangeAdminKit.TestStudio,
    url: [host: "studio.lagrange.test", port: 443, scheme: "https"]

  config :lagrange_admin_kit, LagrangeAdminKit.TestGallery,
    url: [host: "gallery.lagrange.test", port: 443, scheme: "https"]

  config :backpex,
    pubsub_server: LagrangeAdminKit.TestPubSub,
    translator_function: {LagrangeAdminWeb.CoreComponents, :translate_backpex},
    error_translator_function: {LagrangeAdminWeb.CoreComponents, :translate_error}

  config :lagrange_kernel, :operator_password_auth?, true

  config :lagrange_kernel, Lagrange.Platform, pubsub: LagrangeAdminKit.TestPubSub

  config :lagrange_engine, Lagrange.Engine,
    pubsub: Lagrange.Platform.PubSub,
    store: Lagrange.Platform.Ports.Store,
    workspace: Lagrange.Platform.Ports.Workspace,
    tenants: Lagrange.Platform.Ports.Tenants,
    meter: Lagrange.Platform.Ports.Meter,
    resources: [
      consumption: Lagrange.Metering.ConsumptionRecord
    ]

  config :lagrange_kernel, Lagrange.TestKit.Context,
    names: [operator: {[], {LagrangeAdminWeb.OperatorEnrollment, :context_operator}}]
end
