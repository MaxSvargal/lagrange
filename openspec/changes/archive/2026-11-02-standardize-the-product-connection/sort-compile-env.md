# Sort of the `compile_env` reads

D3's rule: a read moves to run time unless the compiled code differs by its value. The tree held 42 reads before section 3, the 43 of the plan counting a comment in `tenant_admission.ex`, and 29 of them sat in web kit, hosting, model access, app and admin kit. Each read is in one table below. Line numbers are those of this change's branch; the moved reads' are those of the branch point, `9df900fa`, since they no longer exist.

## Reads that stay

| File | Line | Verdict | Reason |
| --- | --- | --- | --- |
| `lagrange_admin_kit/lib/lagrange_admin_kit/endpoint.ex` | 45 | compile time | `socket` and `Plug.Session` take the session options when the product's endpoint compiles |
| `lagrange_admin_kit/lib/lagrange_admin_web.ex` | 9 | compile time | `Phoenix.VerifiedRoutes` takes `endpoint:` when each module using it compiles |
| `lagrange_app/lib/lagrange_app/clock.ex` | 8 | compile time | compiles the test kit's call out of a build without it, and `LagrangeTestKit` is not there to call in production |
| `lagrange_app/lib/lagrange_app/config.ex` | 8 | compile time | compiles the test kit's call out of a build without it, and `LagrangeTestKit` is not there to call in production |
| `lagrange_app/lib/lagrange_app/env.ex` | 8 | compile time | compiles the test kit's call out of a build without it, and `LagrangeTestKit` is not there to call in production |
| `lagrange_app/lib/lagrange_app/port.ex` | 9 | compile time | compiles the test kit's call out of a build without it, and `LagrangeTestKit` is not there to call in production |
| `lagrange_engine/lib/lagrange/engine/meter.ex` | 27 | compile time | D11: `Lagrange.Engine, :resources` names resource modules that relationships and calculations take at compile time |
| `lagrange_engine/lib/lagrange/engine/port/fake.ex` | 39 | compile time | a build property: the fake's functions exist only where this is set |
| `lagrange_engine/lib/lagrange/engine/tenant_admission.ex` | 42 | compile time | D11: the cap is an attribute default on the admission row, and a build-wide value keeps nodes from drifting |
| `lagrange_engine/lib/lagrange/engine/workspace.ex` | 73 | compile time | D11: the same `:resources`; `project_table/0` feeds `Lagrange.Engine.Host`'s table when it compiles |
| `lagrange_hosting/lib/lagrange/hosting/environment.ex` | 33 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_hosting/lib/lagrange/hosting/fullstack_image.ex` | 42 | compile time | `@external_resource` and the image tag's digest are computed from this root when the module compiles |
| `lagrange_hosting/lib/lagrange/hosting/operation_record.ex` | 13 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_hosting/lib/lagrange/hosting/project.ex` | 24 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_hosting/lib/lagrange/hosting/sandbox_credential.ex` | 12 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_hosting/lib/lagrange/hosting/sandbox_record.ex` | 13 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_hosting/lib/lagrange/hosting/template.ex` | 11 | compile time | Ash's DSL takes the repo when the resource compiles |
| `lagrange_kernel/lib/lagrange/tenancy/tenant.ex` | 191 | compile time | an Ash relationship takes `member_resource` when the resource compiles; the default is now the third argument |
| `lagrange_kernel/lib/lagrange/tenancy/tenant.ex` | 571 | compile time | an Ash calculation takes `period_platform_tokens` when the resource compiles; the default is now the third argument |
| `lagrange_model_access/lib/lagrange/model_access/cli/env.ex` | 28 | compile time | D11: a credential channel is a property of the build, so a production build has no way to gain this one at run time |
| `lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex` | 40 | compile time | D11: the same, for the `:integration_cli` tier's names |
| `lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex` | 51 | compile time | D11: the operator credential's names are fixed by the build; `operator_credential_env_names/0` asserts that |
| `lagrange_model_access/lib/lagrange/model_access/cli/launch.ex` | 23 | compile time | a production build has no run-time path or variable that widens the sandbox profile |
| `lagrange_resource/lib/lagrange/resource/platform_repo.ex` | 46 | compile time | Ash's DSL takes the repo when the resource compiles, in the fragment every platform resource uses |
| `lagrange_storage/lib/lagrange/assets/asset.ex` | 42 | compile time | a policy's `parent:` and the host project's table are read when the resources compile; the defaults are now in the file |
| `lagrange_web_kit/lib/lagrange_web.ex` | 25 | compile time | `Phoenix.VerifiedRoutes` takes `endpoint:` when each module using it compiles |
| `lagrange_web_kit/lib/lagrange_web.ex` | 26 | compile time | `use Gettext, backend:` takes the backend when each module using it compiles |
| `lagrange_web_kit/lib/lagrange_web.ex` | 67 | compile time | `on_mount` is a compile-time macro, and the hook exists only where a test sandbox does |
| `lagrange_web_kit/lib/lagrange_web/auth_overrides.ex` | 127 | compile time | `AshAuthentication.Phoenix.Overrides` `set` takes a value at compile time; goes with `product_name` in task 7.4 |
| `lagrange_web_kit/lib/lagrange_web/auth_overrides.ex` | 130 | compile time | the same read's `:lagrange_platform` fallback; goes with `product_name` in task 7.4 |
| `lagrange_web_kit/lib/lagrange_web/shell/hooks.ex` | 22 | compile time | `live_session` takes `on_mount` when the product's router compiles, so a run-time read would not reach it |
| `lagrange_web_kit/lib/lagrange_web/shell/pane.ex` | 19 | compile time | `if @markers` decides which `draw/2` is defined, so a production build holds no marker code |
| `lagrange_web_kit/lib/lagrange_web/shell/viewers.ex` | 26 | compile time | `if @markers` decides which clause is defined, so a production build holds no marker code |

## Reads that moved or went

| File | Line | Verdict | Reason |
| --- | --- | --- | --- |
| `lagrange_engine/lib/lagrange/engine/message.ex` | 128 | run time | `pub_sub` has `module(Lagrange.Engine.PubSubBroadcast)` and no `name`, so the PubSub is read when a message is sent |
| `lagrange_engine/lib/lagrange/engine/pipelines/read.ex` | 71 | run time | efforts are compared at validation, so `Lagrange.Engine.Config.efforts/0` answers them when a pipeline is read |
| `lagrange_kernel/lib/lagrange/tenancy/tenant.ex` | 192 | removed | `:lagrange_platform` fallback for `member_resource`; no config sets it, in this tree, in Reelsberry or in Axonn |
| `lagrange_kernel/lib/lagrange/tenancy/tenant.ex` | 569 | removed | `:lagrange_platform` fallback for `period_platform_tokens`; no config sets it |
| `lagrange_storage/lib/lagrange/assets/asset.ex` | 43 | removed | `:lagrange_platform` fallback for the asset's config; no config sets it, and the `moved_asset` boot check went with it |
| `lagrange_hosting/lib/lagrange/hosting/host_request.ex` | 91 | run time | `pub_sub` has `module(Lagrange.Hosting.PubSubBroadcast)` and no `name`, so the PubSub is read when a request is sent |
| `lagrange_hosting/lib/lagrange/hosting/host_request.ex` | 94 | removed | the same read's `:lagrange_platform` fallback; `Lagrange.Platform.Config.pubsub/0` answers |
| `lagrange_admin_kit/lib/lagrange_admin_web/pages.ex` | 161 | run time | the list is built from atoms, and `all/0` and `live_resource_modules/0` run after boot, so nothing compiled differs by the flag |
| `lagrange_web_kit/lib/lagrange_web/interaction/telemetry.ex` | 29 | run time | the read only printed the default into the moduledoc; `sample_rate/0` was already a run-time read, and the doc states the default |
