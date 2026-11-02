# Axonn's framework keys, sorted

Axonn HEAD 0d11bf790. Lagrange worktree HEAD e44ff055a. Axonn's pin is e6e5661ff, 12 commits behind. Readers are in the worktree unless the path starts with `apps/`.

## Count

Measured by parsing `config/{config,dev,prod,runtime,test}.exs` to an AST and walking every `config` call, including calls inside `if`, `case` and `for`. A framework app is one of the 24 packages from `git ls-files 'packages/*/api.snapshot'`. A framework key under a product app is one whose root module starts with a framework prefix. Each sub-key of a keyword list counts as one key. Two calls with a computed key were expanded by hand from the list they loop over: `runtime.exs:476` (2 keys) and `runtime.exs:499` (3 keys).

| Measure | Count |
|---|---|
| Rows below (one per site) | 317 |
| Distinct app and key path | 222 |
| Sites in `config/config.exs` | 119 |
| Sites in `config/dev.exs` | 22 |
| Sites in `config/prod.exs` | 7 |
| Sites in `config/runtime.exs` | 70 |
| Sites in `config/test.exs` | 99 |
| Sites outside `test.exs` | 218 |
| Proposal's figure | 192 |

192 is not reproduced by any cut measured here. The method behind the proposal's figure is not stated. Near misses left out by the definition are `:ex_sandbox` (6), `:ash_sandbox` (3), `:opentelemetry` (11), `:backpex` (3) and `:ash` (2).

## Keys

`value kind` follows the site, so one key can be `env read` in `runtime.exs` and `test fake` in `test.exs`. `default-equal` means the read's own fallback, or the absent value at a read with no fallback, is the same value. `needs compile time` is `yes` only if the compiled code differs by the value. `note` is an addition to the requested columns and carries the home's reason and the compile evidence.

| config file:line | app | key path | value kind | home | reader | needs compile time | note |
|---|---|---|---|---|---|---|---|
| config/config.exs:13 | `:lagrange_hosting` | `Lagrange.Hosting.Publish :prover` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/publish/prover.ex:22` | no |  |
| config/config.exs:14 | `:lagrange_hosting` | `Lagrange.Hosting.Publish :walker` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/publish/walker.ex:17` | no |  |
| config/config.exs:17 | `:lagrange_engine` | `:readers` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/role_options.ex:136` | no | package default to add; framework names framework or a tunable |
| config/config.exs:36 | `:lagrange_engine` | `:pipelines` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl/verifiers/checks_declared.ex:175` | yes | D10 `engine do pipelines`; Axonn's `compile_env!` in application/pipelines.ex:10 and verifier checks_declared.ex:175 |
| config/config.exs:46 | `:lagrange_engine` | `:retired_pipelines` | default-equal | package code default | `apps/axonn/lib/axonn/application/pipelines.ex:11` | yes | delete; the read already answers; Axonn's `compile_env` in application/pipelines.ex:11 |
| config/config.exs:50 | `:lagrange_engine` | `Lagrange.Engine :pipelines` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/config.ex:48` | no | D10 `engine do pipelines` |
| config/config.exs:51 | `:lagrange_engine` | `Lagrange.Engine :pubsub` | differs from the default | config.exs compile-shaping | `packages/lagrange_engine/lib/lagrange/engine/config.ex:52` | yes | `pub_sub` DSL name, message.ex:128 |
| config/config.exs:52 | `:lagrange_engine` | `Lagrange.Engine :task_supervisor` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/config.ex:56` | no | package default to add; framework names framework or a tunable |
| config/config.exs:53 | `:lagrange_engine` | `Lagrange.Engine :queues` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/config.ex:69` | no | D1 `oban: [queues:]` child option |
| config/config.exs:57 | `:lagrange_kernel` | `Lagrange.Platform :pubsub` | differs from the default | config.exs compile-shaping | `packages/lagrange_kernel/lib/lagrange/platform_config.ex:60` | yes | module attribute, hosting host_request.ex:91 |
| config/config.exs:58 | `:lagrange_kernel` | `Lagrange.Platform :task_supervisor` | differs from the default | package code default | `packages/lagrange_kernel/lib/lagrange/platform_config.ex:64` | no | package default to add; framework names framework or a tunable |
| config/config.exs:59 | `:lagrange_kernel` | `Lagrange.Platform :product_name` | differs from the default | product definition or child option | `packages/lagrange_resource/lib/lagrange/config.ex:118` | yes | D10 `identity.name`; see compile column; `set :text` in the Overrides DSL, auth_overrides.ex:127 |
| config/config.exs:63 | `:lagrange_resource` | `:repo` | differs from the default | config.exs compile-shaping | `packages/lagrange_hosting/lib/lagrange/hosting/environment.ex:33` | yes | D3 example; Ash `repo:` in hosting environment.ex:33 and platform_repo.ex:46 |
| config/config.exs:64 | `:lagrange_resource` | `:effects_outbox` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/resource/effects.ex:67` | no | framework names framework; no default today, the read raises when absent |
| config/config.exs:65 | `:lagrange_resource` | `:effects_check` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/resource/effects/check.ex:78` | no | package default to add; framework names framework or a tunable |
| config/config.exs:81 | `:lagrange_resource` | `:tenant_source` | differs from the default | package code default | `packages/lagrange_kernel/lib/lagrange/tenancy/workers/tenant_worker.ex:107` | no | framework names framework; no default today, the read raises when absent |
| config/config.exs:82 | `:lagrange_resource` | `:operator_access` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/resource.ex:214` | no | framework names framework; no default today, the read raises when absent |
| config/config.exs:93 | `:lagrange_kernel` | `Lagrange.Tenancy.Lifecycle :participants` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/tenancy/lifecycle.ex:99` | no | D10 `tenancy do participants` |
| config/config.exs:102 | `:lagrange_kernel` | `Lagrange.Tenancy.Tenant :member_resource` | differs from the default | config.exs compile-shaping | `packages/lagrange_kernel/lib/lagrange/tenancy/tenant.ex:191` | yes | framework names framework; a fallback exists at tenant.ex:192; `has_many` destination in tenant.ex |
| config/config.exs:103 | `:lagrange_kernel` | `Lagrange.Tenancy.Tenant :period_platform_tokens` | differs from the default | config.exs compile-shaping | `packages/lagrange_kernel/lib/lagrange/tenancy/tenant.ex:568` | yes | framework names framework; a fallback exists at tenant.ex:569; calculation module in tenant.ex |
| config/config.exs:105 | `:lagrange_payments` | `:order_numbers` | differs from the default | package code default | `packages/lagrange_payments/lib/lagrange_payments/providers/ameriabank.ex:826` | no | package default to add; framework names framework or a tunable |
| config/config.exs:110 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.Targets :implementation` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/targets.ex:34` | no | framework names framework; no default today, the read raises when absent |
| config/config.exs:113 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CrawlerFile :environment_resource` | differs from the default | package code default | none found | no | dead key, no reader in the worktree, the pin or Axonn; the module hardcodes `Lagrange.Hosting.Environment`; delete |
| config/config.exs:116 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.DomainRegistration :environment_resource` | differs from the default | package code default | none found | no | dead key, no reader in the worktree, the pin or Axonn; the module hardcodes `Lagrange.Hosting.Environment`; delete |
| config/config.exs:119 | `:lagrange_storage` | `Lagrange.Assets.Asset :project_resource` | differs from the default | config.exs compile-shaping | `packages/lagrange_storage/lib/lagrange/assets/asset.ex:47` | yes | framework names framework; a package default needs storage to name hosting; attribute feeding `use Ash.Resource` in asset.ex |
| config/config.exs:120 | `:lagrange_storage` | `Lagrange.Assets.Asset :project_table` | default-equal | package code default | `packages/lagrange_storage/lib/lagrange/assets/asset.ex:46` | yes | delete; the read already answers; attribute feeding `use Ash.Resource` in asset.ex |
| config/config.exs:124 | `:lagrange_resource` | `Lagrange.Verification.Runtime :recorder` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/verification/runtime.ex:95` | no | package default to add; framework names framework or a tunable |
| config/config.exs:126 | `:lagrange_kernel` | `:spend_bound_consulters` | differs from the default | package code default | `packages/lagrange_kernel/lib/lagrange/metering/metering.ex:270` | no | package default to add; framework names framework or a tunable |
| config/config.exs:133 | `:lagrange_engine` | `Lagrange.Engine.Mcp :scopes` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/mcp.ex:116` | no |  |
| config/config.exs:136 | `:lagrange_engine` | `Lagrange.Engine :store` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:137 | `:lagrange_engine` | `Lagrange.Engine :workspace` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:138 | `:lagrange_engine` | `Lagrange.Engine :tenants` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:139 | `:lagrange_engine` | `Lagrange.Engine :meter` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:140 | `:lagrange_engine` | `Lagrange.Engine :resources` | differs from the default | config.exs compile-shaping | `packages/lagrange_engine/lib/lagrange/engine/meter.ex:27` | yes | contradicts D3's run-time claim; `table(...)` DSL, engine/host.ex:26 and :62; `@project` in thread.ex:26 |
| config/config.exs:146 | `:lagrange_engine` | `Lagrange.Engine :hooks` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/platform_ports/tenants.ex:65` | no |  |
| config/config.exs:150 | `:lagrange_engine` | `Lagrange.Engine :event_sinks` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/event_catalogue.ex:60` | no | D10 `engine do event_sinks` |
| config/config.exs:153 | `:lagrange_kernel` | `Lagrange.Webhooks :catalogues` | differs from the default | package code default | `packages/lagrange_kernel/lib/lagrange/webhooks.ex:38` | no | package default to add; framework names framework or a tunable |
| config/config.exs:154 | `:lagrange_kernel` | `Lagrange.Webhooks :disable_after` | default-equal | package code default | `packages/lagrange_kernel/lib/lagrange/webhooks/effects/deliver_webhook.ex:155` | no | delete; the read already answers |
| config/config.exs:157 | `:lagrange_kernel` | `:product` | differs from the default | config.exs compile-shaping | `packages/lagrange_kernel/lib/lagrange/platform_application.ex:34` | no | D1 places it here because code outside the tree reads it |
| config/config.exs:187 | `:lagrange_admin_kit` | `:endpoint` | differs from the default | config.exs compile-shaping | `packages/lagrange_admin_kit/lib/lagrange_admin_web.ex:9` | yes | VerifiedRoutes endpoint, lagrange_admin_web.ex:95 |
| config/config.exs:271 | `:lagrange_engine` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:273 | `:lagrange_hosting` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:275 | `:lagrange_model_access` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:277 | `:lagrange_observability` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:280 | `:lagrange_kernel` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:290 | `:lagrange_billing` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:292 | `:lagrange_storage` | `:ash_domains` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/config.ex:182` | no | D3 `application/0` `env:` |
| config/config.exs:294 | `:lagrange_resource` | `:funnel_store` | differs from the default | product definition or child option | `packages/lagrange_resource/lib/lagrange/resource/objectives.ex:99` | no |  |
| config/config.exs:296 | `:lagrange_observability` | `Lagrange.Observability :engine` | differs from the default | package code default | `packages/lagrange_observability/lib/lagrange/observability/observability.ex:41` | no | framework names framework, value `Lagrange.Engine.Observation` |
| config/config.exs:300 | `:lagrange_observability` | `:telemetry_modules` | differs from the default | package code default | `packages/lagrange_observability/lib/lagrange/observability/catalog.ex:86` | no | package default to add; framework names framework or a tunable |
| config/config.exs:309 | `:lagrange_observability` | `:metric_namespace` | differs from the default | product definition or child option | `packages/lagrange_observability/lib/lagrange/observability/names.ex:81` | no |  |
| config/config.exs:311 | `:lagrange_hosting` | `:sandbox_service_ports` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/spec.ex:63` | no | delete; the read already answers |
| config/config.exs:314 | `:lagrange_billing` | `:sales_contact_url` | differs from the default | product definition or child option | `packages/lagrange_billing/lib/lagrange/billing/billing.ex:528` | no | D2 calls the variable the product's own; it feeds this framework key |
| config/config.exs:315 | `:lagrange_billing` | `:plans_path` | differs from the default | product definition or child option | `packages/lagrange_billing/lib/lagrange/billing/billing.ex:298` | no | set twice in `config.exs` |
| config/config.exs:316 | `:lagrange_site` | `:robots_agent` | differs from the default | product definition or child option | `packages/lagrange_site/lib/lagrange_site/robots.ex:31` | no | set twice in `config.exs` |
| config/config.exs:318 | `:lagrange_billing` | `:plans_path` | differs from the default | product definition or child option | `packages/lagrange_billing/lib/lagrange/billing/billing.ex:298` | no | set twice in `config.exs` |
| config/config.exs:320 | `:lagrange_site` | `:robots_agent` | differs from the default | product definition or child option | `packages/lagrange_site/lib/lagrange_site/robots.ex:31` | no | set twice in `config.exs` |
| config/config.exs:329 | `:lagrange_hosting` | `:sandbox_limits` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/spec.ex:31` | no | named by D3 as a product fact |
| config/config.exs:332 | `:lagrange_browser` | `LagrangeBrowser.BrowserSandbox :limits` | differs from the default | product definition or child option | `packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex:379` | no |  |
| config/config.exs:333 | `:lagrange_browser` | `LagrangeBrowser.BrowserSandbox :admission` | differs from the default | package code default | `packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex:197` | no | package default to add; framework names framework or a tunable |
| config/config.exs:335 | `:lagrange_hosting` | `:sandbox_images` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/fullstack_image/builder.ex:50` | no | delete; the read already answers |
| config/config.exs:351 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :base_domain` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/derive.ex:135` | no | name-table row through `config_keys/0` |
| config/config.exs:352 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_host` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | delete; the read already answers |
| config/config.exs:353 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :admin_host` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | delete; the read already answers |
| config/config.exs:354 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :verification_window_hours` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/verify.ex:105` | no | delete; the read already answers |
| config/config.exs:358 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.AuthorizationLedger :flush_window_ms` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorization_ledger.ex:74` | no | delete; the read already answers |
| config/config.exs:361 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.RouteSource :sandbox_host` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/route_source.ex:137` | no | name-table row through `config_keys/0` |
| config/config.exs:381 | `:lagrange_kernel` | `Lagrange.Metering.Bounds :deduplication_window_ms` | default-equal | package code default | `packages/lagrange_kernel/lib/lagrange/metering/bounds.ex:39` | no | delete; the read already answers |
| config/config.exs:383 | `:lagrange_kernel` | `Lagrange.Metering.Bounds :retention_ms` | default-equal | package code default | `packages/lagrange_kernel/lib/lagrange/metering/bounds.ex:56` | no | delete; the read already answers |
| config/config.exs:387 | `:lagrange_kernel` | `Lagrange.Metering.Changes.DeidentifyTenantRecords :key` | differs from the default | package code default | `packages/lagrange_kernel/lib/lagrange/metering/changes/deidentify_tenant_records.ex:122` | no | dev-only literal; package default with `required_in: [:prod]` in a name-table row |
| config/config.exs:391 | `:axonn` | `LagrangeSite.Discovery :api_key` | default-equal | product's own fact that stays | `apps/axonn/lib/axonn/design/reference/candidates.ex:356` | no | under the product's app, read by Axonn |
| config/config.exs:392 | `:axonn` | `LagrangeSite.Discovery :base_url` | differs from the default | product's own fact that stays | `apps/axonn/lib/axonn/design/reference/candidates.ex:356` | no | under the product's app, read by Axonn |
| config/config.exs:402 | `:lagrange_kernel` | `Lagrange.Mailer :adapter` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/mailer.ex:4` | no |  |
| config/config.exs:405 | `:lagrange_kernel` | `:confirmation_link_on_screen` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/accounts/user/senders/send_new_user_confirmation_email.ex:45` | no |  |
| config/config.exs:412 | `:lagrange_web_kit` | `:endpoint` | differs from the default | config.exs compile-shaping | `packages/lagrange_web_kit/lib/lagrange_web.ex:25` | yes | VerifiedRoutes endpoint, lagrange_web.ex:117 |
| config/config.exs:413 | `:lagrange_web_kit` | `:router` | differs from the default | product definition or child option | `packages/lagrange_web_kit/lib/lagrange_web_kit/routes.ex:27` | no |  |
| config/config.exs:414 | `:lagrange_web_kit` | `:gettext` | differs from the default | config.exs compile-shaping | `packages/lagrange_web_kit/lib/lagrange_web.ex:26` | yes | `use Gettext, backend:`, lagrange_web.ex:51 |
| config/config.exs:416 | `:lagrange_web_kit` | `LagrangeWeb.AssetController :linked` | differs from the default | product definition or child option | `packages/lagrange_web_kit/lib/lagrange_web/controllers/asset_controller.ex:147` | no |  |
| config/config.exs:419 | `:lagrange_web_kit` | `LagrangeWeb.Shell :endpoint` | differs from the default | product definition or child option | `packages/lagrange_web_kit/lib/lagrange_web/shell/transcript.ex:38` | no |  |
| config/config.exs:420 | `:lagrange_web_kit` | `LagrangeWeb.Shell :transcript_host` | differs from the default | product definition or child option | `packages/lagrange_web_kit/lib/lagrange_web/shell/live/transcript_pane/host.ex:33` | no |  |
| config/config.exs:436 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :adapter` | differs from the default | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | no default today; default to add in `application/0` `env:` |
| config/config.exs:437 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :http` | differs from the default | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | no default today; default to add in `application/0` `env:` |
| config/config.exs:438 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :server` | differs from the default | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | no default today; default to add in `application/0` `env:` |
| config/config.exs:439 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :router` | differs from the default | product definition or child option | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:49` | no |  |
| config/config.exs:440 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :render_errors` | differs from the default | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | no default today; default to add in `application/0` `env:` |
| config/config.exs:512 | `:lagrange_hosting` | `Lagrange.Hosting.Workers.RequestActivityScrapeWorker :interval_seconds` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/workers/request_activity_scrape_worker.ex:78` | no | name-table row through `config_keys/0` |
| config/config.exs:521 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :holds_connections?` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/platform_repo_pool_size.ex:43` | no |  |
| config/config.exs:522 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :concurrency` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:60` | no |  |
| config/config.exs:523 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :lease_ms` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/run.ex:119` | no | delete; the read already answers |
| config/config.exs:524 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :renew_ms` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:412` | no | delete; the read already answers |
| config/config.exs:525 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :resume_allowance` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/changes/settle_lapsed_stage.ex:82` | no |  |
| config/config.exs:526 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :await_ms` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:300` | no | delete; the read already answers |
| config/config.exs:530 | `:lagrange_engine` | `Lagrange.Engine.Workers.CompactRunHistoryWorker :enabled?` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/workers/compact_run_history_worker.ex:20` | no | delete; the read already answers |
| config/config.exs:531 | `:lagrange_engine` | `Lagrange.Engine.Workers.CompactRunHistoryWorker :idle_days` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/workers/compact_run_history_worker.ex:29` | no | delete; the read already answers |
| config/config.exs:564 | `:lagrange_engine` | `Lagrange.Engine.TenantAdmission :default_concurrent_run_cap` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/tenant_admission.ex:44` | no | delete; the read already answers; `compile_env` by intent, tenant_admission.ex:42 (a cap must not differ between nodes) |
| config/config.exs:569 | `:lagrange_engine` | `Lagrange.Engine.Profiles.Subjects :prompt_subjects` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/profiles/subjects.ex:78` | no |  |
| config/config.exs:572 | `:lagrange_engine` | `Lagrange.Engine.Pipeline :verification_bound` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/pipeline.ex:597` | no | no default today |
| config/config.exs:575 | `:lagrange_engine` | `Lagrange.Engine.Pipeline :continuation_bound` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/pipeline.ex:625` | no | no default today |
| config/config.exs:579 | `:lagrange_storage` | `Lagrange.Storage.Filesystem :root` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/filesystem.ex:57` | no | name-table row through `config_keys/0` |
| config/config.exs:583 | `:lagrange_storage` | `Lagrange.Storage.Objects :endpoint` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/config.exs:584 | `:lagrange_storage` | `Lagrange.Storage.Objects :bucket` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/config.exs:585 | `:lagrange_storage` | `Lagrange.Storage.Objects :region` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/config.exs:586 | `:lagrange_storage` | `Lagrange.Storage.Objects :access_key_id` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/config.exs:587 | `:lagrange_storage` | `Lagrange.Storage.Objects :secret_access_key` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/config.exs:588 | `:lagrange_storage` | `Lagrange.Storage.Objects :ceilings` | differs from the default | product definition or child option | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:316` | no |  |
| config/config.exs:605 | `:lagrange_engine` | `Lagrange.Engine :harness` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:606 | `:lagrange_engine` | `Lagrange.Engine :models` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | framework names framework; no default today, the read raises when absent; D3 sends a default from a package below the reader through `config_keys/0` |
| config/config.exs:610 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :delegated_driver` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex:183` | no | name-table row through `config_keys/0` |
| config/config.exs:611 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :efforts` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/pipelines/read.ex:71` | no | read at compile by a Spark verifier, read.ex:71; compiled code does not differ |
| config/config.exs:625 | `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :interrupt_grace_ms` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/cli.ex:109` | no | delete; the read already answers |
| config/config.exs:626 | `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :exit_grace_ms` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/cli.ex:110` | no | delete; the read already answers |
| config/config.exs:630 | `:lagrange_engine` | `Lagrange.Engine.Runtime :stop_grace_ms` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/runtime.ex:153` | no | delete; the read already answers |
| config/config.exs:634 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :model` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no |  |
| config/config.exs:635 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :effort` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no |  |
| config/config.exs:636 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :fallback_model` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no | delete; the read already answers |
| config/config.exs:641 | `:lagrange_model_access` | `Lagrange.ModelAccess.Media :rates` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/media.ex:208` | no |  |
| config/config.exs:646 | `:lagrange_engine` | `Lagrange.Engine.Profiles.Defaults :fast_model` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/profiles/defaults.ex:126` | no |  |
| config/config.exs:692 | `:lagrange_engine` | `Lagrange.Engine.Waiting :model` | differs from the default | product definition or child option | `packages/lagrange_engine/lib/lagrange/engine/waiting.ex:95` | no | `Keyword.fetch!`, no default today |
| config/config.exs:713 | `:lagrange_engine` | `Lagrange.Tracing :enabled` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/tracing.ex:53` | no | delete; the read already answers |
| config/dev.exs:5 | `:lagrange_kernel` | `:token_signing_secret` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/secrets.ex:16` | no | dev-local value |
| config/dev.exs:8 | `:lagrange_kernel` | `:identity_base_url` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/accounts/identity_url.ex:18` | no | dev-local value |
| config/dev.exs:10 | `:lagrange_kernel` | `:admin_base_url` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/operators/commands.ex:124` | no | dev-local value |
| config/dev.exs:12 | `:lagrange_kernel` | `:identity_from` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/mailer/identity.ex:25` | no | dev-local value |
| config/dev.exs:86 | `:lagrange_kernel` | `:operator_password_auth?` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/operators/checks/password_auth_enabled.ex:16` | no | dev-local value |
| config/dev.exs:126 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :base_domain` | env read | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/derive.ex:135` | no | dev-local value |
| config/dev.exs:127 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_host` | env read | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | dev-local value |
| config/dev.exs:128 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :admin_host` | env read | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | dev-local value |
| config/dev.exs:132 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.RouteSource :sandbox_host` | env read | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/route_source.ex:137` | no | dev-local value |
| config/dev.exs:140 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :enabled` | differs from the default | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex:291` | no | dev-local value |
| config/dev.exs:141 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :interval` | differs from the default | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex:117` | no | dev-local value |
| config/dev.exs:146 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyClient :admin_socket` | differs from the default | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:369` | no | dev-local value |
| config/dev.exs:181 | `:lagrange_web_kit` | `:pane_markers` | differs from the default | config.exs compile-shaping | `packages/lagrange_web_kit/lib/lagrange_web/shell/pane.ex:19` | yes | markup compiled in, shell/pane.ex:19 |
| config/dev.exs:208 | `:lagrange_storage` | `Lagrange.Storage.Filesystem :root` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/filesystem.ex:57` | no | dev-local value |
| config/dev.exs:214 | `:lagrange_storage` | `Lagrange.Storage.Objects :endpoint` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | dev-local value |
| config/dev.exs:215 | `:lagrange_storage` | `Lagrange.Storage.Objects :bucket` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | dev-local value |
| config/dev.exs:216 | `:lagrange_storage` | `Lagrange.Storage.Objects :region` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | dev-local value |
| config/dev.exs:217 | `:lagrange_storage` | `Lagrange.Storage.Objects :access_key_id` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | dev-local value |
| config/dev.exs:218 | `:lagrange_storage` | `Lagrange.Storage.Objects :secret_access_key` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | dev-local value |
| config/dev.exs:237 | `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :dev_credential_env` | differs from the default | config.exs compile-shaping | `packages/lagrange_model_access/lib/lagrange/model_access/cli/env.ex:28` | no | kept for the build property, not code shape; `compile_env` by intent, cli/env.ex:28 (a prod build has no credential channel) |
| config/dev.exs:274 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :dev_ambient_credentials?` | differs from the default | product's own fact that stays | `packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex:83` | no | dev-local value |
| config/dev.exs:285 | `:lagrange_kernel` | `:dev_compose` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:89` | no | dev-local value |
| config/prod.exs:28 | `:lagrange_kernel` | `Lagrange.Mailer :adapter` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/mailer.ex:4` | no |  |
| config/prod.exs:45 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :operator_credential_env` | differs from the default | config.exs compile-shaping | `packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex:51` | no | kept for the build property, not code shape; `compile_env` by intent, cli/invoke.ex:51 (names are compile-time) |
| config/prod.exs:49 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :model` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no |  |
| config/prod.exs:50 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :effort` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no |  |
| config/prod.exs:51 | `:lagrange_model_access` | `Lagrange.ModelAccess.Pins :fallback_model` | differs from the default | product definition or child option | `packages/lagrange_model_access/lib/lagrange/model_access/pins.ex:50` | no |  |
| config/prod.exs:54 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :enabled` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex:291` | no | prod default |
| config/prod.exs:57 | `:lagrange_kernel` | `Lagrange.Platform :root_extras` | differs from the default | product definition or child option | `packages/lagrange_kernel/lib/lagrange/platform_config.ex:72` | no |  |
| config/runtime.exs:23 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :bot_token` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:22` | no | name-table row through `config_keys/0` |
| config/runtime.exs:24 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :bot_username` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:30` | no | name-table row through `config_keys/0` |
| config/runtime.exs:25 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :webhook_secret` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:34` | no | name-table row through `config_keys/0` |
| config/runtime.exs:26 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :operator_chat_id` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:26` | no | name-table row through `config_keys/0` |
| config/runtime.exs:38 | `:lagrange_resource` | `Lagrange.Verification.Runtime :mode` | default-equal | package code default | `packages/lagrange_resource/lib/lagrange/verification/runtime.ex:27` | no | delete; the read already answers |
| config/runtime.exs:51 | `:lagrange_storage` | `Lagrange.Storage.Filesystem :root` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/filesystem.ex:57` | no | name-table row through `config_keys/0` |
| config/runtime.exs:61 | `:lagrange_storage` | `Lagrange.Storage.Objects :endpoint` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/runtime.exs:62 | `:lagrange_storage` | `Lagrange.Storage.Objects :bucket` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/runtime.exs:63 | `:lagrange_storage` | `Lagrange.Storage.Objects :region` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/runtime.exs:64 | `:lagrange_storage` | `Lagrange.Storage.Objects :access_key_id` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/runtime.exs:65 | `:lagrange_storage` | `Lagrange.Storage.Objects :secret_access_key` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | name-table row through `config_keys/0` |
| config/runtime.exs:66 | `:lagrange_storage` | `Lagrange.Storage.Objects :browser_endpoint` | env read | package code default | `packages/lagrange_storage/lib/lagrange/storage/objects/presign.ex:31` | no | name-table row through `config_keys/0` |
| config/runtime.exs:79 | `:lagrange_kernel` | `Lagrange.Metering.Changes.DeidentifyTenantRecords :key` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/metering/changes/deidentify_tenant_records.ex:122` | no | name-table row through `config_keys/0` |
| config/runtime.exs:88 | `:axonn` | `LagrangeSite.Discovery :api_key` | env read | product's own fact that stays | `apps/axonn/lib/axonn/design/reference/candidates.ex:356` | no | under the product's app, read by Axonn |
| config/runtime.exs:116 | `:lagrange_model_access` | `Lagrange.ModelAccess.Images.Gemini :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/images/gemini.ex:36` | no | name-table row through `config_keys/0` |
| config/runtime.exs:120 | `:lagrange_model_access` | `Lagrange.ModelAccess.Transcription.OpenAI :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/transcription/openai.ex:32` | no | name-table row through `config_keys/0` |
| config/runtime.exs:124 | `:lagrange_model_access` | `Lagrange.ModelAccess.Api :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/api.ex:88` | no | name-table row through `config_keys/0` |
| config/runtime.exs:206 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :http` | env read | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | name-table row through `config_keys/0` |
| config/runtime.exs:220 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :base_domain` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/derive.ex:135` | no | name-table row through `config_keys/0` |
| config/runtime.exs:221 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_host` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | name-table row through `config_keys/0` |
| config/runtime.exs:283 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_origins` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/origin.ex:65` | no | name-table row through `config_keys/0` |
| config/runtime.exs:288 | `:lagrange_kernel` | `:token_signing_secret` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/secrets.ex:16` | no | name-table row through `config_keys/0` |
| config/runtime.exs:294 | `:lagrange_kernel` | `:identity_base_url` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/identity_url.ex:18` | no | name-table row through `config_keys/0` |
| config/runtime.exs:308 | `:lagrange_kernel` | `:admin_base_url` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/operators/commands.ex:124` | no | name-table row through `config_keys/0` |
| config/runtime.exs:317 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :admin_host` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorize.ex:69` | no | name-table row through `config_keys/0` |
| config/runtime.exs:331 | `:lagrange_kernel` | `:identity_from` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/mailer/identity.ex:25` | no | name-table row through `config_keys/0` |
| config/runtime.exs:340 | `:axonn` | `LagrangeSite.Discovery :api_key` | env read | product's own fact that stays | `apps/axonn/lib/axonn/design/reference/candidates.ex:356` | no | under the product's app, read by Axonn |
| config/runtime.exs:347 | `:lagrange_model_access` | `Lagrange.ModelAccess.Images.Gemini :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/images/gemini.ex:36` | no | name-table row through `config_keys/0` |
| config/runtime.exs:350 | `:lagrange_model_access` | `Lagrange.ModelAccess.Transcription.OpenAI :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/transcription/openai.ex:32` | no | name-table row through `config_keys/0` |
| config/runtime.exs:353 | `:lagrange_model_access` | `Lagrange.ModelAccess.Api :api_key` | env read | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/api.ex:88` | no | name-table row through `config_keys/0` |
| config/runtime.exs:358 | `:lagrange_kernel` | `:identity_base_url` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/identity_url.ex:18` | no | name-table row through `config_keys/0` |
| config/runtime.exs:365 | `:lagrange_kernel` | `:confirmation_link_on_screen` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/user/senders/send_new_user_confirmation_email.ex:45` | no | name-table row through `config_keys/0` |
| config/runtime.exs:372 | `:lagrange_kernel` | `:operator_password_auth?` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/operators/checks/password_auth_enabled.ex:16` | no | name-table row through `config_keys/0` |
| config/runtime.exs:383 | `:lagrange_billing` | `:sales_contact_url` | env read | product definition or child option | `packages/lagrange_billing/lib/lagrange/billing/billing.ex:528` | no | D2 calls the variable the product's own; it feeds this framework key |
| config/runtime.exs:387 | `:lagrange_billing` | `Lagrange.Billing :rates` | env read | package code default | `packages/lagrange_billing/lib/lagrange/billing/rates.ex:23` | no | name-table row through `config_keys/0` |
| config/runtime.exs:393 | `:lagrange_billing` | `Lagrange.Billing :secret_key` | env read | package code default | `packages/lagrange_billing/lib/lagrange/billing/billing.ex:110` | no | name-table row through `config_keys/0` |
| config/runtime.exs:401 | `:lagrange_payments` | `:ameriabank` | env read | package code default | `packages/lagrange_payments/lib/lagrange_payments/providers/ameriabank.ex:832` | no | name-table row through `config_keys/0` |
| config/runtime.exs:418 | `:lagrange_hosting` | `Lagrange.Hosting.StripeConnect :client_id` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:135` | no | name-table row through `config_keys/0` |
| config/runtime.exs:419 | `:lagrange_hosting` | `Lagrange.Hosting.StripeConnect :secret_key` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:136` | no | name-table row through `config_keys/0` |
| config/runtime.exs:425 | `:lagrange_engine` | `Lagrange.Engine.Workers.CompactRunHistoryWorker :enabled?` | env read | package code default | `packages/lagrange_engine/lib/lagrange/engine/workers/compact_run_history_worker.ex:20` | no | name-table row through `config_keys/0` |
| config/runtime.exs:429 | `:lagrange_hosting` | `Lagrange.Hosting.ReapStorage :reclaim?` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex:232` | no | name-table row through `config_keys/0` |
| config/runtime.exs:431 | `:lagrange_hosting` | `Lagrange.Hosting.ReapStorage :grace_seconds` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex:129` | no | name-table row through `config_keys/0` |
| config/runtime.exs:432 | `:lagrange_hosting` | `Lagrange.Hosting.ReapStorage :retention_days` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex:218` | no | name-table row through `config_keys/0` |
| config/runtime.exs:438 | `:lagrange_hosting` | `Lagrange.Hosting.Workers.IdleSandboxSweepWorker :enabled?` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/workers/idle_sandbox_sweep_worker.ex:66` | no | name-table row through `config_keys/0` |
| config/runtime.exs:444 | `:lagrange_hosting` | `Lagrange.Hosting.StoreSnapshot :root` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/store_snapshot.ex:286` | no | name-table row through `config_keys/0` |
| config/runtime.exs:450 | `:lagrange_hosting` | `Lagrange.Hosting.StoreSnapshot :depth` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/store_snapshot.ex:278` | no | name-table row through `config_keys/0` |
| config/runtime.exs:455 | `:lagrange_hosting` | `Lagrange.Hosting.DataStore :pg_bin_dir` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/data_store/pg_tools.ex:41` | no | name-table row through `config_keys/0` |
| config/runtime.exs:456 | `:lagrange_hosting` | `Lagrange.Hosting.DataStore :dump_host` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/data_store/dump.ex:239` | no | name-table row through `config_keys/0` |
| config/runtime.exs:457 | `:lagrange_hosting` | `Lagrange.Hosting.DataStore :dump_port` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/data_store/dump.ex:241` | no | name-table row through `config_keys/0` |
| config/runtime.exs:476 | `:lagrange_kernel` | `Lagrange.Mailer.UnisenderGo.Credential :key` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/mailer/unisender_go/credential.ex:50` | no | name-table row through `config_keys/0` |
| config/runtime.exs:476 | `:lagrange_kernel` | `Lagrange.Mailer.UnisenderGo.Credential :endpoint` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/mailer/unisender_go/credential.ex:67` | no | name-table row through `config_keys/0` |
| config/runtime.exs:499 | `:lagrange_hosting` | `Lagrange.Hosting.AiGateway :anthropic_key` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_gateway.ex:68` | no | name-table row through `config_keys/0` |
| config/runtime.exs:499 | `:lagrange_hosting` | `Lagrange.Hosting.AiGateway :openai_key` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_gateway.ex:126` | no | name-table row through `config_keys/0` |
| config/runtime.exs:499 | `:lagrange_hosting` | `Lagrange.Hosting.AiToken :gateway_url` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex:81` | no | name-table row through `config_keys/0` |
| config/runtime.exs:506 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyClient :admin_socket` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:369` | no | name-table row through `config_keys/0` |
| config/runtime.exs:514 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyClient :platform_upstreams` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:157` | no | name-table row through `config_keys/0` |
| config/runtime.exs:518 | `:lagrange_hosting` | `Lagrange.Hosting.FullstackImage :rebuild` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/fullstack_image.ex:157` | no | name-table row through `config_keys/0` |
| config/runtime.exs:522 | `:lagrange_hosting` | `Lagrange.Hosting.ReencryptCredentials :previous_key` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/reencrypt_credentials.ex:72` | no | name-table row through `config_keys/0` |
| config/runtime.exs:525 | `:lagrange_hosting` | `:blueprint_secret_defaults` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex:247` | no | name-table row through `config_keys/0` |
| config/runtime.exs:537 | `:lagrange_hosting` | `Lagrange.Hosting.AiToken :gateway_url` | differs from the default | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex:81` | no | non-prod fallback when the variable is unset |
| config/runtime.exs:605 | `:lagrange_hosting` | `Lagrange.Hosting.Credentials :host_from_sandbox` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:313` | no | name-table row through `config_keys/0` |
| config/runtime.exs:620 | `:lagrange_hosting` | `Lagrange.Hosting.Schema :prewarm_dir` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/schema.ex:134` | no | name-table row through `config_keys/0` |
| config/runtime.exs:631 | `:lagrange_browser` | `LagrangeBrowser.BrowserSandbox :host_root` | env read | package code default | `packages/lagrange_browser/lib/lagrange_browser/browser_sandbox.ex:111` | no | name-table row through `config_keys/0` |
| config/runtime.exs:672 | `:lagrange_hosting` | `:sandbox_memory_low_mb` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/lifecycle.ex:317` | no |  |
| config/runtime.exs:673 | `:lagrange_hosting` | `:verify_host_preconditions` | differs from the default | product definition or child option | `packages/lagrange_hosting/lib/lagrange/hosting/extension.ex:67` | no |  |
| config/runtime.exs:692 | `:lagrange_hosting` | `:sandbox_database` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:296` | no | name-table row through `config_keys/0` |
| config/runtime.exs:730 | `:lagrange_hosting` | `:sandbox_mechanisms` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/registry.ex:101` | no | name-table row through `config_keys/0` |
| config/runtime.exs:746 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :enabled` | env read | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex:291` | no | name-table row through `config_keys/0` |
| config/runtime.exs:753 | `:lagrange_kernel` | `Lagrange.Platform.Drain :start_paused` | env read | package code default | `packages/lagrange_kernel/lib/lagrange/platform_drain.ex:84` | no | name-table row through `config_keys/0` |
| config/runtime.exs:763 | `:lagrange_engine` | `Lagrange.Tracing :enabled` | env read | package code default | `packages/lagrange_engine/lib/lagrange/tracing.ex:53` | no | name-table row through `config_keys/0` |
| config/test.exs:10 | `:lagrange_admin_kit` | `:test_screens` | differs from the default | config.exs compile-shaping | `packages/lagrange_admin_kit/lib/lagrange_admin_web/pages.ex:161` | yes | pages compiled in, pages.ex:161 |
| config/test.exs:13 | `:lagrange_admin_kit` | `LagrangeAdminWeb.AtlasLive.Feed :ttl_ms` | differs from the default | package code default | `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/atlas_live/feed.ex:42` | no | D5 `suite/0` |
| config/test.exs:49 | `:lagrange_engine` | `:pipelines` | differs from the default | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl/verifiers/checks_declared.ex:175` | yes | the suite's pipeline list, test pipelines included; Axonn's `compile_env!` in application/pipelines.ex:10 and verifier checks_declared.ex:175 |
| config/test.exs:92 | `:lagrange_engine` | `:retired_pipelines` | differs from the default | product's own fact that stays | `apps/axonn/lib/axonn/application/pipelines.ex:11` | yes | a test-only retired pipeline; read at compile; Axonn's `compile_env` in application/pipelines.ex:11 |
| config/test.exs:94 | `:lagrange_kernel` | `:token_signing_secret` | test fake | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/secrets.ex:16` | no | test secret |
| config/test.exs:96 | `:lagrange_kernel` | `:identity_base_url` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/accounts/identity_url.ex:18` | no | Axonn test port |
| config/test.exs:98 | `:lagrange_kernel` | `:admin_base_url` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/operators/commands.ex:124` | no | Axonn test host |
| config/test.exs:100 | `:lagrange_kernel` | `:identity_from` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/mailer/identity.ex:25` | no | Axonn test sender |
| config/test.exs:104 | `:lagrange_resource` | `:test_isolation` | test fake | product's own fact that stays | `packages/lagrange_resource/test/support/lagrange/resource/test/isolation.ex:336` | no | names the product's test support |
| config/test.exs:106 | `:lagrange_engine` | `Lagrange.Engine.Test :glue` | test fake | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/glue.ex:25` | no | names the product's test support |
| config/test.exs:108 | `:lagrange_engine` | `Lagrange.TestKit.GeneratedApp :glue` | test fake | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/generated_app.ex:57` | no | names the product's test support |
| config/test.exs:110 | `:lagrange_engine` | `Lagrange.Ports.Conformance :suites` | differs from the default | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/conformance/ports.ex:107` | no | names the product's test support |
| config/test.exs:113 | `:lagrange_resource` | `Lagrange.Verification.Runtime :mode` | differs from the default | package code default | `packages/lagrange_resource/lib/lagrange/verification/runtime.ex:27` | no | D5 `suite/0` |
| config/test.exs:150 | `:lagrange_web_kit` | `:sql_sandbox` | differs from the default | config.exs compile-shaping | `packages/lagrange_web_kit/lib/lagrange_web.ex:67` | yes | plug compiled in only when true, lagrange_web.ex:67 |
| config/test.exs:153 | `:lagrange_web_kit` | `:pane_markers` | differs from the default | config.exs compile-shaping | `packages/lagrange_web_kit/lib/lagrange_web/shell/pane.ex:19` | yes | markup compiled in, shell/pane.ex:19 |
| config/test.exs:159 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_origins` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/origin.ex:65` | no | D5 `suite/0` |
| config/test.exs:163 | `:lagrange_kernel` | `Lagrange.Verification.Resolver :implementation` | test fake | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/verification/resolver.ex:39` | no | names the product's test support |
| config/test.exs:166 | `:lagrange_engine` | `Lagrange.Examples :app` | differs from the default | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/examples/formatter.ex:79` | no | names the product's test support |
| config/test.exs:167 | `:lagrange_engine` | `Lagrange.Examples :generators` | test fake | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/examples/given.ex:253` | no | names the product's test support |
| config/test.exs:168 | `:lagrange_engine` | `Lagrange.Examples :fakes` | test fake | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/test_kit/examples/fakes.ex:31` | no | names the product's test support |
| config/test.exs:174 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.AuthorizationLedger :periodic_flush?` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/authorization_ledger.ex:191` | no | D5 `suite/0` |
| config/test.exs:178 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.Pacing :periodic_sweep?` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/pacing.ex:308` | no | D5 `suite/0` |
| config/test.exs:179 | `:lagrange_hosting` | `Lagrange.Hosting.Routing.Pacing :confirm_issuance?` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/pacing.ex:314` | no | D5 `suite/0` |
| config/test.exs:182 | `:lagrange_model_access` | `:resume_interrupted_steps?` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/kernel.ex:56` | no | D5 `suite/0` |
| config/test.exs:185 | `:lagrange_hosting` | `:recover_sandboxes_at_boot?` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/extension.ex:104` | no | D5 `suite/0` |
| config/test.exs:195 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :endpoint` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:80` | no | names the product's test support |
| config/test.exs:196 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :case` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:95` | no | names the product's test support |
| config/test.exs:197 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :browser_case` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:84` | no | names the product's test support |
| config/test.exs:198 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :gate_pane` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:117` | no | names the product's test support |
| config/test.exs:199 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :gate_path` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:117` | no | names the product's test support |
| config/test.exs:200 | `:lagrange_test_kit_web` | `LagrangeWeb.Journey :root` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/journey.ex:334` | no | names the product's test support |
| config/test.exs:203 | `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :case` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:175` | no | names the product's test support |
| config/test.exs:204 | `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :gettext` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:88` | no | names the product's test support |
| config/test.exs:205 | `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :parks` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:84` | no | names the product's test support |
| config/test.exs:209 | `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :renderers` | differs from the default | product's own fact that stays | `packages/lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:97` | no | names the product's test support |
| config/test.exs:295 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :http` | differs from the default | product's own fact that stays | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | Axonn test port |
| config/test.exs:296 | `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :server` | differs from the default | package code default | `packages/lagrange_web_kit/lib/lagrange_web/internal_endpoint.ex:27` | no | D5 `suite/0` |
| config/test.exs:310 | `:lagrange_hosting` | `Lagrange.Hosting.Routing :base_domain` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/routing/derive.ex:135` | no | D5 `suite/0` |
| config/test.exs:316 | `:lagrange_engine` | `Lagrange.Engine :store` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:317 | `:lagrange_engine` | `Lagrange.Engine :workspace` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:318 | `:lagrange_engine` | `Lagrange.Engine :tenants` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:319 | `:lagrange_engine` | `Lagrange.Engine :meter` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:323 | `:lagrange_engine` | `Lagrange.Engine :harness` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:324 | `:lagrange_engine` | `Lagrange.Engine :models` | test fake | package code default | `packages/lagrange_engine/lib/lagrange/engine/binding.ex:37` | no | D5 `suite/0` |
| config/test.exs:332 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :concurrency` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:60` | no | D5 `suite/0` |
| config/test.exs:333 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :lease_ms` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/run.ex:119` | no | D5 `suite/0` |
| config/test.exs:334 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :renew_ms` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:412` | no | D5 `suite/0` |
| config/test.exs:335 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :resume_allowance` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/changes/settle_lapsed_stage.ex:82` | no | default-equal |
| config/test.exs:336 | `:lagrange_engine` | `Lagrange.Engine.StageRunner :await_ms` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex:300` | no | D5 `suite/0` |
| config/test.exs:339 | `:lagrange_hosting` | `Lagrange.Hosting.Workers.IdleSandboxSweepWorker :enabled?` | default-equal | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/workers/idle_sandbox_sweep_worker.ex:66` | no | default-equal |
| config/test.exs:340 | `:lagrange_hosting` | `Lagrange.Hosting.Sandboxes :impl` | test fake | product's own fact that stays | `packages/lagrange_hosting/lib/lagrange/hosting/sandboxes.ex:51` | no | names Axonn's fake |
| config/test.exs:341 | `:lagrange_engine` | `Lagrange.Engine.Workers.CompactRunHistoryWorker :enabled?` | default-equal | package code default | `packages/lagrange_engine/lib/lagrange/engine/workers/compact_run_history_worker.ex:20` | no | default-equal |
| config/test.exs:348 | `:lagrange_observability` | `Lagrange.Observability.Supervisor :rollups?` | differs from the default | package code default | `packages/lagrange_observability/lib/lagrange/observability/supervisor.ex:25` | no | D5 `suite/0` |
| config/test.exs:349 | `:lagrange_observability` | `Lagrange.Observability.Supervisor :queue_depth_ms` | differs from the default | package code default | `packages/lagrange_observability/lib/lagrange/observability/supervisor.ex:26` | no | D5 `suite/0` |
| config/test.exs:350 | `:lagrange_observability` | `Lagrange.Observability.Supervisor :step_cost?` | differs from the default | package code default | `packages/lagrange_observability/lib/lagrange/observability/supervisor.ex:22` | no | D5 `suite/0` |
| config/test.exs:370 | `:lagrange_storage` | `Lagrange.Storage.Repository.Guard :verify_at_boot?` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/repository/guard.ex:131` | no | product's integration switch |
| config/test.exs:375 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :verify_at_boot?` | env read | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/engine/roles/model/guard.ex:99` | no | product's integration switch |
| config/test.exs:376 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :delegated_driver` | env read | product's own fact that stays | `packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex:183` | no | product's integration switch |
| config/test.exs:382 | `:lagrange_engine` | `Lagrange.Engine.Roles.Model :integration_credential_env` | differs from the default | config.exs compile-shaping | `packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex:40` | no | kept for the build property, not code shape; `compile_env` by intent, cli/invoke.ex:40 (never read by a prod build) |
| config/test.exs:387 | `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :interrupt_grace_ms` | differs from the default | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/cli.ex:109` | no | D5 `suite/0` |
| config/test.exs:388 | `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :exit_grace_ms` | differs from the default | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/cli.ex:110` | no | D5 `suite/0` |
| config/test.exs:390 | `:lagrange_engine` | `Lagrange.Engine.Runtime :stop_grace_ms` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/runtime.ex:153` | no | D5 `suite/0` |
| config/test.exs:397 | `:lagrange_engine` | `Lagrange.Engine.Prompt.Versions :cache` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/prompt/versions.ex:91` | no | D5 `suite/0` |
| config/test.exs:401 | `:lagrange_engine` | `Lagrange.Engine.Tenants.ActiveCache :ttl_ms` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/tenants/active_cache.ex:28` | no | D5 `suite/0` |
| config/test.exs:412 | `:lagrange_kernel` | `Lagrange.Mailer :adapter` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/mailer.ex:4` | no | D5 `suite/0` |
| config/test.exs:419 | `:lagrange_kernel` | `Lagrange.Mailer.UnisenderGo.Credential :key` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/mailer/unisender_go/credential.ex:50` | no | D5 `suite/0` |
| config/test.exs:420 | `:lagrange_kernel` | `Lagrange.Mailer.UnisenderGo.Credential :endpoint` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/mailer/unisender_go/credential.ex:67` | no | D5 `suite/0` |
| config/test.exs:454 | `:lagrange_engine` | `Lagrange.Engine.Port.Fake :enabled` | differs from the default | config.exs compile-shaping | `packages/lagrange_engine/lib/lagrange/engine/port/fake.ex:39` | yes | fake.ex:39 calls it a property of the build |
| config/test.exs:462 | `:lagrange_engine` | `Lagrange.Engine.Invariants :after_transition` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/invariants.ex:66` | no | D5 `suite/0` |
| config/test.exs:473 | `:lagrange_engine` | `Lagrange.Engine.Waiting :enabled` | differs from the default | package code default | `packages/lagrange_engine/lib/lagrange/engine/waiting.ex:139` | no | D5 `suite/0` |
| config/test.exs:483 | `:lagrange_engine` | `Lagrange.Engine.Port.AgentRuns :adapter` | test fake | product's own fact that stays | `packages/lagrange_engine/lib/lagrange/engine/port/agent_runs.ex:220` | no | names the product's test support |
| config/test.exs:493 | `:lagrange_storage` | `Lagrange.Storage.Filesystem :root` | differs from the default | package code default | `packages/lagrange_storage/lib/lagrange/storage/filesystem.ex:57` | no | D5 `suite/0` |
| config/test.exs:497 | `:lagrange_storage` | `Lagrange.Storage.Objects :endpoint` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | product's test object store |
| config/test.exs:498 | `:lagrange_storage` | `Lagrange.Storage.Objects :bucket` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | product's test object store |
| config/test.exs:499 | `:lagrange_storage` | `Lagrange.Storage.Objects :region` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | product's test object store |
| config/test.exs:500 | `:lagrange_storage` | `Lagrange.Storage.Objects :access_key_id` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | product's test object store |
| config/test.exs:501 | `:lagrange_storage` | `Lagrange.Storage.Objects :secret_access_key` | env read | product's own fact that stays | `packages/lagrange_storage/lib/lagrange/storage/objects.ex:821` | no | product's test object store |
| config/test.exs:509 | `:lagrange_hosting` | `:sandbox_image_autobuild` | differs from the default | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/extension.ex:91` | no | D5 `suite/0` |
| config/test.exs:521 | `:lagrange_hosting` | `Lagrange.Hosting.StripeConnect :req_options` | test fake | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:126` | no | D5 `suite/0` |
| config/test.exs:522 | `:lagrange_hosting` | `Lagrange.Hosting.StripeConnect :secret_key` | test fake | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:136` | no | D5 `suite/0` |
| config/test.exs:526 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :bot_token` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:22` | no | D5 `suite/0` |
| config/test.exs:527 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :bot_username` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:30` | no | D5 `suite/0` |
| config/test.exs:528 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :webhook_secret` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:34` | no | D5 `suite/0` |
| config/test.exs:529 | `:lagrange_kernel` | `Lagrange.Accounts.Notification.Telegram :req_options` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/accounts/notification/telegram.ex:86` | no | D5 `suite/0` |
| config/test.exs:536 | `:lagrange_kernel` | `Lagrange.Webhooks :req_options` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/webhooks/effects/deliver_webhook.ex:87` | no | D5 `suite/0` |
| config/test.exs:541 | `:lagrange_hosting` | `Lagrange.Hosting.AiGateway :req_options` | test fake | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_gateway.ex:252` | no | D5 `suite/0` |
| config/test.exs:542 | `:lagrange_hosting` | `Lagrange.Hosting.AiGateway :anthropic_key` | test fake | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_gateway.ex:68` | no | D5 `suite/0` |
| config/test.exs:543 | `:lagrange_hosting` | `Lagrange.Hosting.AiGateway :openai_key` | test fake | package code default | `packages/lagrange_hosting/lib/lagrange/hosting/ai_gateway.ex:126` | no | D5 `suite/0` |
| config/test.exs:547 | `:lagrange_model_access` | `Lagrange.ModelAccess.Images.Gemini :api_key` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/images/gemini.ex:36` | no | default-equal |
| config/test.exs:548 | `:lagrange_model_access` | `Lagrange.ModelAccess.Images.Gemini :req_options` | test fake | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/images/gemini.ex:31` | no | D5 `suite/0` |
| config/test.exs:552 | `:lagrange_model_access` | `Lagrange.ModelAccess.Transcription.OpenAI :api_key` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/transcription/openai.ex:32` | no | default-equal |
| config/test.exs:553 | `:lagrange_model_access` | `Lagrange.ModelAccess.Transcription.OpenAI :req_options` | test fake | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/transcription/openai.ex:27` | no | D5 `suite/0` |
| config/test.exs:558 | `:lagrange_model_access` | `Lagrange.ModelAccess.Api :api_key` | default-equal | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/api.ex:88` | no | default-equal |
| config/test.exs:559 | `:lagrange_model_access` | `Lagrange.ModelAccess.Api :req_options` | test fake | package code default | `packages/lagrange_model_access/lib/lagrange/model_access/api.ex:163` | no | D5 `suite/0` |
| config/test.exs:562 | `:lagrange_kernel` | `:tenant_content_domains` | test fake | package code default | `packages/lagrange_kernel/lib/lagrange/tenancy/content.ex:168` | no | D5 `suite/0` |
| config/test.exs:570 | `:lagrange_kernel` | `Lagrange.TestKit.Context :names` | test fake | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/test_kit/context.ex:48` | no | names the product's test support |
| config/test.exs:578 | `:lagrange_app` | `:test_kit` | differs from the default | config.exs compile-shaping | `packages/lagrange_app/lib/lagrange_app/clock.ex:8` | yes | test seams compiled in, clock.ex:8 |
| config/test.exs:580 | `:lagrange_kernel` | `:dev_compose` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:89` | no | Axonn's compose file |
| config/test.exs:582 | `:lagrange_kernel` | `:operator_password_auth?` | differs from the default | product's own fact that stays | `packages/lagrange_kernel/lib/lagrange/operators/checks/password_auth_enabled.ex:16` | no | the admin suite's choice |

## Totals

| Home | Sites | Distinct keys |
|---|---|---|
| package code default | 186 | 139 |
| product definition or child option | 48 | 42 |
| config.exs compile-shaping | 20 | 19 |
| product's own fact that stays | 63 | 50 |
| All | 317 | 222 (a key with sites in two homes counts once here) |

| Value kind | Sites |
|---|---|
| default-equal | 30 |
| differs from the default | 160 |
| test fake | 33 |
| env read | 94 |

| Compile | Sites |
|---|---|
| needs compile time: yes | 22 |
| needs compile time: no | 295 |
| reader `none found` | 2 |

## Keys that stay in config

A key stays when its home is `config.exs compile-shaping` or `product's own fact that stays`. One line per distinct key.

| app | key path | files | reason |
|---|---|---|---|
| `:lagrange_engine` | `Lagrange.Engine :pubsub` | config | `pub_sub` DSL name, message.ex:128 |
| `:lagrange_kernel` | `Lagrange.Platform :pubsub` | config | module attribute, hosting host_request.ex:91 |
| `:lagrange_resource` | `:repo` | config | D3 example; Ash `repo:` in hosting environment.ex:33 and platform_repo.ex:46 |
| `:lagrange_kernel` | `Lagrange.Tenancy.Tenant :member_resource` | config | framework names framework; a fallback exists at tenant.ex:192; `has_many` destination in tenant.ex |
| `:lagrange_kernel` | `Lagrange.Tenancy.Tenant :period_platform_tokens` | config | framework names framework; a fallback exists at tenant.ex:569; calculation module in tenant.ex |
| `:lagrange_storage` | `Lagrange.Assets.Asset :project_resource` | config | framework names framework; a package default needs storage to name hosting; attribute feeding `use Ash.Resource` in asset.ex |
| `:lagrange_engine` | `Lagrange.Engine :resources` | config | contradicts D3's run-time claim; `table(...)` DSL, engine/host.ex:26 and :62; `@project` in thread.ex:26 |
| `:lagrange_kernel` | `:product` | config | D1 places it here because code outside the tree reads it |
| `:lagrange_admin_kit` | `:endpoint` | config | VerifiedRoutes endpoint, lagrange_admin_web.ex:95 |
| `:axonn` | `LagrangeSite.Discovery :api_key` | config, runtime | under the product's app, read by Axonn |
| `:axonn` | `LagrangeSite.Discovery :base_url` | config | under the product's app, read by Axonn |
| `:lagrange_web_kit` | `:endpoint` | config | VerifiedRoutes endpoint, lagrange_web.ex:117 |
| `:lagrange_web_kit` | `:gettext` | config | `use Gettext, backend:`, lagrange_web.ex:51 |
| `:lagrange_kernel` | `:token_signing_secret` | dev, test | dev-local value; test secret |
| `:lagrange_kernel` | `:identity_base_url` | dev, test | dev-local value; Axonn test port |
| `:lagrange_kernel` | `:admin_base_url` | dev, test | dev-local value; Axonn test host |
| `:lagrange_kernel` | `:identity_from` | dev, test | dev-local value; Axonn test sender |
| `:lagrange_kernel` | `:operator_password_auth?` | dev, test | dev-local value; the admin suite's choice |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing :base_domain` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing :platform_host` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing :admin_host` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing.RouteSource :sandbox_host` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :enabled` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyReconciler :interval` | dev | dev-local value |
| `:lagrange_hosting` | `Lagrange.Hosting.Routing.CaddyClient :admin_socket` | dev | dev-local value |
| `:lagrange_web_kit` | `:pane_markers` | dev, test | markup compiled in, shell/pane.ex:19 |
| `:lagrange_storage` | `Lagrange.Storage.Filesystem :root` | dev | dev-local value |
| `:lagrange_storage` | `Lagrange.Storage.Objects :endpoint` | dev, test | dev-local value; product's test object store |
| `:lagrange_storage` | `Lagrange.Storage.Objects :bucket` | dev, test | dev-local value; product's test object store |
| `:lagrange_storage` | `Lagrange.Storage.Objects :region` | dev, test | dev-local value; product's test object store |
| `:lagrange_storage` | `Lagrange.Storage.Objects :access_key_id` | dev, test | dev-local value; product's test object store |
| `:lagrange_storage` | `Lagrange.Storage.Objects :secret_access_key` | dev, test | dev-local value; product's test object store |
| `:lagrange_model_access` | `Lagrange.ModelAccess.Backend.DelegatedCli :dev_credential_env` | dev | kept for the build property, not code shape; `compile_env` by intent, cli/env.ex:28 (a prod build has no credential channel) |
| `:lagrange_engine` | `Lagrange.Engine.Roles.Model :dev_ambient_credentials?` | dev | dev-local value |
| `:lagrange_kernel` | `:dev_compose` | dev, test | dev-local value; Axonn's compose file |
| `:lagrange_engine` | `Lagrange.Engine.Roles.Model :operator_credential_env` | prod | kept for the build property, not code shape; `compile_env` by intent, cli/invoke.ex:51 (names are compile-time) |
| `:lagrange_hosting` | `Lagrange.Hosting.AiToken :gateway_url` | runtime | non-prod fallback when the variable is unset |
| `:lagrange_admin_kit` | `:test_screens` | test | pages compiled in, pages.ex:161 |
| `:lagrange_engine` | `:pipelines` | test | the suite's pipeline list, test pipelines included; Axonn's `compile_env!` in application/pipelines.ex:10 and verifier checks_declared.ex:175 |
| `:lagrange_engine` | `:retired_pipelines` | test | a test-only retired pipeline; read at compile; Axonn's `compile_env` in application/pipelines.ex:11 |
| `:lagrange_resource` | `:test_isolation` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.Engine.Test :glue` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.TestKit.GeneratedApp :glue` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.Ports.Conformance :suites` | test | names the product's test support |
| `:lagrange_web_kit` | `:sql_sandbox` | test | plug compiled in only when true, lagrange_web.ex:67 |
| `:lagrange_kernel` | `Lagrange.Verification.Resolver :implementation` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.Examples :app` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.Examples :generators` | test | names the product's test support |
| `:lagrange_engine` | `Lagrange.Examples :fakes` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :endpoint` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :case` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :browser_case` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :gate_pane` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :gate_path` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Journey :root` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :case` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :gettext` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :parks` | test | names the product's test support |
| `:lagrange_test_kit_web` | `LagrangeWeb.Surface.Test :renderers` | test | names the product's test support |
| `:lagrange_web_kit` | `LagrangeWeb.InternalEndpoint :http` | test | Axonn test port |
| `:lagrange_hosting` | `Lagrange.Hosting.Sandboxes :impl` | test | names Axonn's fake |
| `:lagrange_storage` | `Lagrange.Storage.Repository.Guard :verify_at_boot?` | test | product's integration switch |
| `:lagrange_engine` | `Lagrange.Engine.Roles.Model :verify_at_boot?` | test | product's integration switch |
| `:lagrange_engine` | `Lagrange.Engine.Roles.Model :delegated_driver` | test | product's integration switch |
| `:lagrange_engine` | `Lagrange.Engine.Roles.Model :integration_credential_env` | test | kept for the build property, not code shape; `compile_env` by intent, cli/invoke.ex:40 (never read by a prod build) |
| `:lagrange_engine` | `Lagrange.Engine.Port.Fake :enabled` | test | fake.ex:39 calls it a property of the build |
| `:lagrange_engine` | `Lagrange.Engine.Port.AgentRuns :adapter` | test | names the product's test support |
| `:lagrange_kernel` | `Lagrange.TestKit.Context :names` | test | names the product's test support |
| `:lagrange_app` | `:test_kit` | test | test seams compiled in, clock.ex:8 |

`product's own` rows in `dev.exs` and `test.exs` stay because a local or suite value has no other place to live. None of them ship in a release. A compile `no` row in the table above with a `compile_env` note is deliberately read at compile today, for a property of the build. Moving those to run time drops that property, so D3 needs a recorded exception or a decision.

## `compile_env` sites with no Axonn framework key

`admin_kit` `endpoint.ex:45` reads `session_options` under the product's `otp_app`, which is not a framework key by the definition. `fullstack_image.ex:42` (`:root`), `launch.ex:23` (`:permit_extra_subpaths`) and `interaction/telemetry.ex:29` are compile reads Axonn sets no framework key for. They have no row above and need sorting from the package side.
