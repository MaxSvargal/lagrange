## Context

`lagrange_hosting`, `lagrange_model_access` and `lagrange_browser` depend on `ex_sandbox`; the first two on `ash_sandbox`. The platform already wraps most of what the products call: `Lagrange.Hosting.Provision.allowlist_refusal/1`, `Lagrange.Hosting.Egress`, `Lagrange.Hosting.Registry.mechanisms/0`, `Lagrange.Hosting.Interface.sandbox_status/2`, `Lagrange.Hosting.ReencryptCredentials`, `Lagrange.ModelAccess.Cli.Launch.confinement_opts/3`, and the kit double `Lagrange.Hosting.Test.Mechanism` (`testing/FR-311`). What the products still do themselves is the launch probe, the `:ex_sandbox` settings in `runtime.exs`, the mechanism doubles in tests, and a handful of one-line calls. Reelsberry depends on `lagrange_model_access` and not on `lagrange_hosting`, which places its one call.

Axonn's gateway step lives in `ops/host/deploy.sh --gateway` over the platform's `deploy-lock.sh`, `accounts.sh` and `gateway.sh`; its capability report in `ops/host/probe.sh`. The platform's `mix host.probe` already runs `<product>-sandbox-launch probe|state` over `LagrangeHost.Remote`.

## Goals / Non-Goals

**Goals:** every product line in the mapping below has a platform replacement or a verdict; a product cannot add a new direct reference without `precommit` saying which package to extend; the probe and the gateway step have one owner.

**Non-Goals:** see `proposal.md`. Also not here: a second mechanism double in the kit (the products' doubles are the kit's `:healthy`, `:failing` and `:healing` modes, plus the sandbox builder added below) and a Docker fixture in the kit (`materialized_sandbox.ex` stays a product fixture, built through the kit's sandbox and the `docker` stack name).

## Decisions

### The gate reads module positions from the AST, with the list in the package's app env

`LagrangeGen.Encapsulated.references(root, encapsulated)` parses each `lib/**/*.ex`, `test/**/*.ex{,s}` and `config/**/*.exs` at the product root and under `apps/*/` with `Code.string_to_quoted/2` and walks `{:__aliases__, meta, [root | _]}` nodes whose first segment is a declared root. Strings, comments and docs never reach the walk (`platform/FR-132/S5`). `LagrangeGen.Encapsulated.Check` finds the declaring packages as `Mix.Project.deps_paths/0` entries whose loaded app spec carries `lagrange_encapsulates` in `env`, so a package declares its list once, in `mix.exs`'s `application/0`, next to `lagrange_extensions`. `lagrange_hosting` and `lagrange_model_access` declare `[ExSandbox, AshSandbox]`, `lagrange_browser` declares `[ExSandbox]`. A finding is blocking; the message names the module and the package.

Alternatives: a `.gatehouse.exs` list of modules per product (a rule held as data the product edits; the package knows what it wraps, the product does not), a regex over the files (catches prose and misses `alias ExSandbox.Mechanism, as: M`), `Mix.Xref` (needs the product compiled with tracers and sees no `config/`).

The step lands beside the restated-deps step of `lane/upgrade-shared-pins`: `{:"encapsulated libraries", LagrangeGen.Encapsulated.Check}` in `priv/base/.gatehouse.exs`, the install task and the goldens, and `Lagrange.Product.Upgrade.gate_encapsulated/1` through that lane's `gate/2` helper (the two lanes meet in `upgrade.ex`, `.gatehouse.exs` and the goldens; the merge takes both entries).

### Stack names in `sandbox_mechanisms`

`Lagrange.Hosting.Registry.mechanisms/0` resolves `:beam`, `:gateway` and `:docker` to the library modules, and `:beam` to the gateway client when `:ex_sandbox, :gateway_client, :socket_path` is set, which is the rule Axonn's `runtime.exs` held. A module still resolves to itself, so a product's own mechanism and the kit's double keep working. The name-table row `LAGRANGE_SANDBOX_MECHANISMS` parses `beam` to `%{elixir: :beam}` and `docker` to `%{docker: :docker}`; a product's `test.exs` writes `%{elixir: :beam}`.

### The settings move into `Lagrange.Hosting.Extension.config_keys/0`

| Variable | Setting | Parse |
| --- | --- | --- |
| `LAGRANGE_SANDBOX_MECHANISMS` | `{:lagrange_hosting, nil, :sandbox_mechanisms}` | `beam`, `docker` as above; else `%{}` |
| `LAGRANGE_SANDBOX_GATEWAY_SOCKET` | `{:ex_sandbox, :gateway_client, :socket_path}` | the path when `File.lstat/1` reports `:other`, else `nil` |
| `LAGRANGE_SANDBOX_TOOLCHAIN` | `{:ex_sandbox, :beam, :exec_path}` and part of `:extra_ro_binds`, `:exec_env` | colon-separated roots; `<root>/bin` each; the root holding `.mix` gives `MIX_HOME` |
| `LAGRANGE_SANDBOX_PREWARM` | `{:lagrange_hosting, Lagrange.Hosting.Schema, :prewarm_dir}` and part of `:extra_ro_binds`, `:exec_env` | one directory; `bin/esbuild` and `bin/tailwind` under it give `MIX_ESBUILD_PATH`, `MIX_TAILWIND_PATH` |
| `LAGRANGE_BROWSER_ROOT` | `{:lagrange_browser, LagrangeBrowser.BrowserSandbox, :host_root}` and part of `:extra_ro_binds` | the directory plus `/etc/fonts` |
| `SANDBOX_CREDENTIAL_KEY` | `{:ash_sandbox, AshSandbox.EncryptedSecret, :key}` (in `Lagrange.ModelAccess.Extension`, which owns the boot check) | required in `:prod` |

`extra_ro_binds` and `exec_env` are the union of three variables plus the tenant socket directory (`LAGRANGE_TENANT_DB_HOST`, when absolute) and `/etc/alternatives`. `Lagrange.Product.Runtime` emits one row per variable and does not collapse two rows that set one key, so each of the two settings has one row, declared on `LAGRANGE_SANDBOX_MECHANISMS`: the beam settings matter only once a mechanism runs. Their parses (`Lagrange.Hosting.SandboxSettings.extra_ro_binds/1`, `exec_env/1`) ignore the row's value and read the four sources through `Lagrange.Env.get/2`, which a test overrides with `with_env/1`; with no source set a parse answers `nil` and the runtime drops the row, which is Axonn's `if sandbox_ro_binds != []`. The `XDG_RUNTIME_DIR` fallback for the socket goes; the generated playbook writes the variable (`deployment/FR-122`).

Alternatives: a `config :lagrange_hosting, sandbox: [...]` passthrough copied into `:ex_sandbox` at boot (a second place for the same settings and an `Application.put_env` the package's surface rule forbids), rows with `default:` for the static tuning (`Runtime.config/2` emits set variables only, by design `platform/FR-087`).

### The functions

In `Lagrange.Hosting` (`sandbox.ex`), beside the lifecycle delegates:

```elixir
@type sandbox_status :: ExSandbox.Mechanism.status()
@spec container_runtime_available?() :: boolean()
@spec allowlist_refusal_message(term()) :: String.t() | nil
@spec rehearsal_placeholder() :: binary()
```

`container_runtime_available?/0` reads `Lagrange.Config.get_env(:lagrange_hosting, :container_runtime, ExSandbox.Mechanism.Docker)` and asks it, which is Axonn's seam moved up one layer; a test sets `container_runtime: Dead`. `allowlist_refusal_message/1` is `Provision.allowlist_refusal/1` then `Allowlist.describe/1`. `rehearsal_placeholder/0` is `ReencryptCredentials`' dump of a fixed placeholder under the current key. `Lagrange.Hosting.Egress.parse/1` wraps `Allowlist.parse(entries, HostAliases.detect())` for the product tests that validate a default allowlist.

In `Lagrange.ModelAccess.Cli.Launch`:

```elixir
@type confined :: %{cmd: String.t(), args: [String.t()], cd: String.t(), env: [{String.t(), String.t()}]}
@spec confine(String.t(), [String.t()], String.t()) ::
        {:ok, confined()} | {:error, {:cannot_enforce, atom(), term()}}
```

It permits the directory, reads the program's install prefix (two directories up from the binary, as Reelsberry computes it), and sets `egress: :none`. It sits in `Launch` because that is where the package already wraps `Confinement`, and because Reelsberry depends on `lagrange_model_access` only.

Not re-exported: `ExSandbox.Sandbox` (a product builds one through the kit, `Lagrange.Hosting.Test.Mechanism.sandbox/1`, or never), `ExSandbox.Conformance` and `Capability` (library tests), `Hardening.tier/0` (the platform records it on the sandbox record; a test reads the record).

### The probe

`Lagrange.Hosting.SandboxProbe.run/0 :: no_return()` is Axonn's `probe_sandbox/0` with the product app replaced by `Application.load(:ex_sandbox)`, since a release `eval` loads the release config first. The mechanism choice goes through `Registry.resolve(:beam)` so the probe and the platform agree (`deployment/FR-232/S4`). `SandboxProbe.probe/2` takes the mechanism and an `:id` and returns `{:ok, root} | {:error, reason}`; `SandboxProbe.report/1` prints the line for either and answers `:ok | :error`, so a test grades both without halting; `run/0` is the two with `System.halt(1)` on `:error`. The kit double answers `call/5` in the test's node, so the probe's `:code.root_dir/0` call has an answer. The unit template's `ExecStart` becomes `... eval Lagrange.Hosting.SandboxProbe.run()`; `lagrange_release_module` stays for the setup units. `<Product>.Release.probe_sandbox/0` is deprecated in the hosting CHANGELOG and removed by the products at their next pin.

### The gateway step and the capability report

`packages/lagrange_host/priv/bin/gateway-switch.sh` is Axonn's branch with `axonn` read from `LAGRANGE_PRODUCT` and the paths from `accounts.sh`, tested like `release_probe_test.exs` (stubbed `systemctl`, `LAGRANGE_*` overrides). `mix host.gateway` runs it over `LagrangeHost.Remote`. `mix host.probe --capabilities` evaluates `Lagrange.Hosting.SandboxProbe.capabilities/0` through the release, which prints Axonn's `probe.sh` report from `ExSandbox.Capability.check_all/0` and `Hardening.tier/0`. The Molecule scenario of `deployment/FR-091` keeps grading the behaviour; the unit tests here grade the scripts' branches.

### Enforcement

`platform/FR-132` and `testing/FR-1030/S1`: the `precommit` step above, in every product's gates. `platform/FR-133` and `deployment/FR-232`: the package tests the contract names, plus `mix gatehouse.api`'s snapshot of the new exports. `deployment/FR-233`: the `lagrange_host` script tests and the existing Molecule scenario. The products' migration: the gate, once their pin takes it.

### Reuse record (Principle XI)

- `Lagrange.Hosting.Provision.allowlist_refusal/1`, `Lagrange.Hosting.Egress`: adopted, the new functions compose them.
- `Lagrange.Hosting.Registry`: adopted and extended with name resolution.
- `Lagrange.Hosting.Extension.config_keys/0`, `Lagrange.Product.Runtime`, `Lagrange.Product.Names`: adopted for the settings; no new config mechanism.
- `Lagrange.ModelAccess.Cli.Launch.confinement_opts/3`: adopted as the home of `confine/3`; its options are for the CLI's home directory and toolchain, so `confine/3` builds its own narrower list.
- `Lagrange.Hosting.Test.Mechanism`: adopted; one builder added. `Lagrange.Hosting.Test.Generators`: looked at, generates records not mechanism structs.
- `LagrangeGen.TestHygiene.Check`, `LagrangeGen.RestatedDeps.Check` (other lane): the shape of the new check; the latter's `Mix.Project.deps_paths/0` walk is reused.
- `lagrange_host/priv/bin/release.sh`, `gateway.sh`, `deploy-lock.sh`, `accounts.sh`, `mix host.probe`: adopted under the new script and task.
- `Lagrange.Hosting.HostPreconditions.verify!/0`: looked at; it refuses at boot and prints no table, so the report stays its own function.

## Per-file mapping

Verdicts: **keep** (product behaviour; rewrite onto the platform call named), **move** (the subject is the platform or the library; the test goes there), **delete** (a duplicate of a platform test, or a test of a line that no longer exists in the product).

### Axonn `lib`

| File | Call | Replacement |
| --- | --- | --- |
| `apps/axonn/lib/axonn/release.ex` | `probe_sandbox/0`, the `Beam`/`Gateway` aliases, `probe_mechanism/0`, `probe_storage/1` | delete; the unit calls `Lagrange.Hosting.SandboxProbe.run/0` |
| `apps/axonn/lib/axonn/studio/environments.ex` | `container_runtime().runtime_available?()` and the `:axonn` seam | `Lagrange.Hosting.container_runtime_available?/0`; tests set `with_config(:lagrange_hosting, container_runtime: Dead)` |
| same | `ExSandbox.Egress.Allowlist.describe(refusal)` after `Hosting.Provision.allowlist_refusal/1` | `Lagrange.Hosting.allowlist_refusal_message(reason)`; the product appends its own sentence |
| same | docs naming `Allowlist.parse/2`, `Proxy.target/2` | reword |
| `apps/axonn/lib/axonn/studio.ex` | `@type` field `ExSandbox.Mechanism.status()` | `Lagrange.Hosting.sandbox_status()` |
| same | doc naming `AshSandbox.Internal.OwnerCheck` | reword |
| `apps/axonn/lib/axonn/release/rehearsal_export.ex` | `AshSandbox.EncryptedSecret.dump_to_native(@placeholder_secret, [])` | `Lagrange.Hosting.rehearsal_placeholder()` |
| `apps/axonn/lib/axonn/design/templates/recorder/sandbox.ex`, `apps/axonn/lib/axonn/build/renders/browser.ex` | docs only | reword |
| `apps/axonn_web/lib/axonn_web/components/studio/preview_panel.ex` | `@type` field `ExSandbox.Mechanism.status()` | `Lagrange.Hosting.sandbox_status()` |
| `apps/axonn_web/lib/axonn_web/live/studio/messages.ex` | `ExSandbox.Mechanism.Docker.runtime_available?()` | `Lagrange.Hosting.container_runtime_available?/0` |

### Axonn `config`

| File:line | Line | Replacement |
| --- | --- | --- |
| `config/config.exs:365` | `config :ex_sandbox, :egress, verdict_socket_path:` | stays (atoms; a product-local path) |
| `config/config.exs:368` | `config :ex_sandbox, :beam, workspace_slots … templates: :any` | stays (atoms; see Non-Goals) |
| `config/dev.exs:202` | `config :ash_sandbox, AshSandbox.EncryptedSecret, key:` | delete; `SANDBOX_CREDENTIAL_KEY` in the developer's environment, read by the row |
| `config/test.exs:434` | same | delete; the kit sets the test key |
| `config/test.exs:438` | `config :ex_sandbox, :beam, templates: [...]` | stays (atoms) |
| `config/test.exs:513` | `sandbox_mechanisms: %{elixir: ExSandbox.Mechanism.Beam}` | `%{elixir: :beam}` |
| `config/runtime.exs:48` | the prod key from `SANDBOX_CREDENTIAL_KEY` | delete; the row |
| `config/runtime.exs:513-564` | toolchain, prewarm, browser root, binds, `exec_env` | delete; the rows |
| `config/runtime.exs:568` | `config :ex_sandbox, :beam, slice: … swap_max_mb:` | stays (atoms) |
| `config/runtime.exs:617-642` | gateway socket, `gateway?`, `sandbox_mechanisms` | delete; the rows |

### Axonn `mix.exs` and ops

| File | Line | Replacement |
| --- | --- | --- |
| `apps/axonn/mix.exs:123-130` | `ex_sandbox` pin, `ash_sandbox` | `platform/FR-105` |
| `ops/host/deploy.sh --gateway` | the gateway branch and `gateway_pending` | `mix host.gateway`; delete the branch once the task is on the pin |
| `ops/host/probe.sh` | the capability report | `mix host.probe --capabilities`; delete |
| `ops/ansible/molecule/push_deploy/verify.yml` | greps `probe_sandbox: FAILED -- :mechanism_error` | unchanged text; the platform prints the same line |
| `ops/host/MEASURED.md`, `ops/host/axonn.env.example`, `ops/caddy/Caddyfile` | prose | reword or keep; outside the gate |

### Axonn tests, library subject (4, move to `ex_sandbox`)

`apps/axonn/test/axonn/hosting/conformance_test.exs`, `apps/axonn/test/promoted/fit_sandboxes_to_their_use/vm_sizing_test.exs`, `apps/axonn/test/promoted/let_sandboxes_outlive_a_deploy/egress_without_platform_test.exs`, `apps/axonn/test/promoted/let_sandboxes_outlive_a_deploy/switch_keeps_sandboxes_test.exs`.

### Axonn tests, platform subject (22)

| File | Verdict |
| --- | --- |
| `apps/axonn/test/axonn/engine/roles/model/delegated_cli_unconfinable_host_test.exs` | move to `lagrange_model_access` |
| `apps/axonn/test/axonn/hosting/beam/browser_admission_test.exs` | move to `lagrange_hosting`; the sandbox through the kit |
| `apps/axonn/test/axonn/hosting/credential_probe_test.exs` | move the probe cases to `lagrange_hosting`; delete the conformance restatements |
| `apps/axonn/test/axonn/hosting/domain_interface_test.exs` | move |
| `apps/axonn/test/axonn/hosting/environment_allowlist_update_test.exs` | move; the state tables through `Lagrange.Hosting.SandboxRecord`'s own, the disjointness assert goes to the library |
| `apps/axonn/test/axonn/hosting/fullstack_image_test.exs` | delete (`packages/lagrange_hosting/test/lagrange/hosting/fullstack_image_test.exs`) |
| `apps/axonn/test/axonn/hosting/gateway_backend_test.exs` | move; the inline double becomes the kit's |
| `apps/axonn/test/axonn/hosting/lifecycle_test.exs` | move |
| `apps/axonn/test/axonn/hosting/memory_floor_test.exs` | move; the sandbox through the kit |
| `apps/axonn/test/axonn/hosting/provision_grants_test.exs` | move |
| `apps/axonn/test/axonn/hosting/provision_test.exs` | move; the tier read from the record, the aliases through `Lagrange.Hosting.Egress` |
| `apps/axonn/test/axonn/hosting/refusal_collector_test.exs` | move |
| `apps/axonn/test/axonn/hosting/sandbox_status_test.exs` | move |
| `apps/axonn/test/axonn/hosting/status_watcher_test.exs` | move; the inline double becomes the kit's |
| `apps/axonn/test/axonn/workers/idle_sandbox_sweep_worker_test.exs` | move |
| `apps/axonn/test/hosting/reencrypt_credentials_test.exs` | move; the oracle becomes `ReencryptCredentials.report/0` |
| `apps/axonn/test/promoted/a_recreated_environment_reclaims_its_address_test.exs` | move |
| `apps/axonn/test/promoted/bring_apps_back_after_a_restart/boot_recovery_test.exs` | move |
| `apps/axonn/test/promoted/fit_sandboxes_to_their_use/soft_limit_test.exs` | move |
| `apps/axonn/test/promoted/heal_at_point_of_use_test.exs` | move; `HealingMechanism` becomes `install(:healing)` |
| `apps/axonn/test/promoted/open_app_network_on_demand/host_request_test.exs` | delete (`host_request_broadcast_test.exs` covers the broadcast); move what it adds |
| `apps/axonn/test/promoted/repair_is_recorded_test.exs` | move |

### Axonn tests, mixed (7)

| File | Verdict |
| --- | --- |
| `apps/axonn/test/axonn/design/free_the_designer/designer_egress_test.exs` | keep S2 through `Lagrange.ModelAccess.Cli.Launch.confine/3`; S4 moves to the library |
| `apps/axonn/test/axonn/hosting/docker_reachability_test.exs` | move the address recording to `lagrange_hosting` on the `docker` stack name; the loopback publish moves to the library |
| `apps/axonn/test/axonn/hosting/network_grant_test.exs` | move the grant refusals to `lagrange_hosting` through `Lagrange.Hosting.Egress.parse/1`; the class table moves to the library |
| `apps/axonn/test/axonn/hosting/publish/an_unroutable_mechanism_is_refused_at_admission_test.exs` | move the admission cases; the Beam addressing case moves to the library |
| `apps/axonn/test/promoted/open_app_network_on_demand/public_egress_test.exs` | move to `lagrange_hosting` through `Egress.parse/1` |
| `apps/axonn/test/promoted/stand_up_the_production_host/stand_up_the_production_host_test.exs` | keep as the host grader; its sandbox launches go through `mix host.probe --capabilities` and `Lagrange.Hosting.SandboxProbe.probe/1`; the egress and `env -i` asserts move to the library |
| `apps/axonn/test/promoted/stand_up_the_production_host/support/host_grader.ex` | keep; the sandbox through the kit, the parse through `Egress.parse/1`, the launch through `SandboxProbe.probe/1` |

### Axonn tests, product subject (40, keep)

Inline `@behaviour ExSandbox.Mechanism` doubles become `Lagrange.Hosting.Test.Mechanism.install/2` with `set_status/2` and `fail_next/2`; `%ExSandbox.Sandbox{}` fixtures become `Lagrange.Hosting.Test.Mechanism.sandbox/1`; `ExSandbox.Mechanism.Docker` in `sandbox_mechanisms` becomes `:docker`; the status type becomes `{Lagrange.Hosting, :sandbox_status}`.

| File | Change |
| --- | --- |
| `apps/axonn/test/axonn/build/renders/sandbox_browser_test.exs` | double |
| `apps/axonn/test/axonn/engine/pipeline_test.exs` | comment |
| `apps/axonn/test/axonn/hosting/beam_bundlers_config_test.exs` | delete; `sandbox_settings_test.exs` grades the rows |
| `apps/axonn/test/axonn/hosting/gateway_selection_test.exs` | delete; same |
| `apps/axonn/test/axonn/hosting/limits_test.exs` | doc |
| `apps/axonn/test/axonn/hosting/publish/the_starter_app_publishes_docker_test.exs` | `ExSandbox.execute/3` becomes `Lagrange.Hosting.execute_in_sandbox/3` |
| `apps/axonn/test/axonn/model_access/cli_launch_golden_test.exs` | trace `Lagrange.ModelAccess.Cli.Launch.port_options/3` instead of `Confinement.confine/2` |
| `apps/axonn/test/axonn/resource/tenant_isolation/adopting_the_extension_changes_no_authorization_outcome_test.exs` | doc |
| `apps/axonn/test/axonn/studio/environment_default_allowlist_test.exs` | `Lagrange.Hosting.Egress.parse/1` |
| `apps/axonn/test/axonn/studio/environment_lifecycle_test.exs` | the seam under `:lagrange_hosting` |
| `apps/axonn/test/axonn/studio/environment_targeting/an_auto_created_environment_is_a_development_one_test.exs` | doc |
| `apps/axonn/test/axonn/studio/fullstack_handoff_test.exs` | double |
| `apps/axonn/test/axonn/studio/preview_mechanism_test.exs` | `%{elixir: :beam}`; assert the stack name through `Lagrange.Hosting.Registry.fetch/1` |
| `apps/axonn/test/axonn/studio/preview_status_test.exs` | comment |
| `apps/axonn/test/axonn/studio/preview_test.exs` | comment |
| `apps/axonn/test/axonn/workers/backend_generation_worker_test.exs` | double |
| `apps/axonn/test/platform/isolation/every_isolated_resource_test.exs` | string |
| `apps/axonn/test/promoted/capture_browser_recovers_a_lost_run/lost_run_test.exs` | double and sandbox |
| `apps/axonn/test/promoted/handoff_with_issues_test.exs` | double |
| `apps/axonn/test/promoted/platform_checks_delivered_layout/platform_checks_delivered_layout_test.exs` | double |
| `apps/axonn/test/promoted/prewarm_a_beam_sandbox_from_the_host/beam_prewarm_config_test.exs` | delete; `sandbox_settings_test.exs` |
| `apps/axonn/test/promoted/release_entrypoints_test.exs` | walk the apps the release holds, read from `Application.spec/1`, not a literal list |
| `apps/axonn/test/promoted/retire_blueprints/old_apps_test.exs` | sandbox |
| `apps/axonn/test/support/fake_mechanism.ex` | delete; 113 users take `install/2` |
| `apps/axonn/test/support/healing_mechanism.ex` | delete; `install(:healing)` |
| `apps/axonn/test/support/host_mechanism.ex` | delete; `install/2` plus `set_status/2`; its two users read the address from the kit |
| `apps/axonn/test/support/materialized_sandbox.ex` | keep; sandbox through the kit, stack `:docker`, `Lagrange.Hosting.execute_in_sandbox/3` |
| `apps/axonn/test/support/routing_fixture.ex` | doc |
| `apps/axonn/test/support/sandbox_reaper.ex` | the label string stays (prose) |
| `apps/axonn_web/test/axonn_web/browser/live_cli_test.exs` | `:docker` |
| `apps/axonn_web/test/axonn_web/browser/state_completeness_test.exs` | `{Lagrange.Hosting, :sandbox_status}` |
| `apps/axonn_web/test/axonn_web/browser/studio_shell_test.exs` | double |
| `apps/axonn_web/test/axonn_web/live/studio/environment_pane_subscription_test.exs` | double |
| `apps/axonn_web/test/axonn_web/live/studio_environment_stop_test.exs` | double |
| `apps/axonn_web/test/axonn_web/live/studio_journey_test.exs` | double |
| `apps/axonn_web/test/axonn_web/live/studio_preview_resume_test.exs` | double |
| `apps/axonn_web/test/axonn_web/plugs/cold_start_test.exs` | double |
| `apps/axonn_web/test/axonn_web/plugs/crawler_file_cold_path_test.exs` | double |
| `apps/axonn_web/test/axonn_web/responsiveness_conformance_exclusions_test.exs` | doc |
| `apps/axonn_web/test/axonn_web/studio_status_budget_test.exs` | double |

### Reelsberry

| File | Line | Replacement |
| --- | --- | --- |
| `apps/reelsberry/lib/reelsberry/media/command.ex` | `Confinement.confine({path, args}, permit_path: dir, permit_read_subpaths: [...], egress: :none)` | `Lagrange.ModelAccess.Cli.Launch.confine(path, args, dir)`; the error shape is unchanged |
| `config/runtime.exs:6-13` | the prod key from `SANDBOX_CREDENTIAL_KEY` | delete; the row arrives through the `Lagrange.Product.Runtime.config/2` loop already there |
| `apps/reelsberry/mix.exs:47-50` | the `ex_sandbox` pin | `platform/FR-105` |
| `apps/reelsberry/test/promoted/run_a_tool_as_a_host_process/command_stage_test.exs` | no reference | keep |

## Risks / Trade-offs

- [The gate lands in products before they migrate] → it reaches a product only through its pin, and the migration lane runs on the same pin; `mix lagrange.upgrade` reports the findings before the pin lands.
- [`SANDBOX_CREDENTIAL_KEY` becomes a table row] → the generated playbook then lists it (`deployment/FR-122/S1`); the host roles already write it, so the playbook row names what the host holds. A product with the key in a non-row place sees `mix lagrange.doctor` name it.
- [Two lanes edit `.gatehouse.exs`, the goldens and `upgrade.ex`] → each adds one entry; the merge keeps both.
- [The probe's output is grepped by Axonn's Molecule verify] → the lines are kept byte for byte.
- [The XDG fallback for the gateway socket goes] → the playbook writes `LAGRANGE_SANDBOX_GATEWAY_SOCKET` from the serve user's runtime directory; a host without the variable runs in-process, which is the pre-gateway posture.

## Open Questions

- Whether `lagrange_browser` should also answer `BrowserSandbox`-side questions a product may ask the library later; none in the mapping today.
