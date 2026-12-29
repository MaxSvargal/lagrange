# Changelog

## Unreleased

### Breaking

- Removed `Lagrange.Hosting.Publish.MigrationClassifier` (`analyze/1`, `classify/1`, `version_from_path/1`), the alias past its 2026-12-07 removal date; neither Axonn nor Reelsberry calls it.

### Changes

- A site whose first failed restart settled its sandbox `failed` for the tenant's reasons is told to the operators once after 30 minutes, as one that keeps failing already was (`sandbox/FR-291`).
- A start or restart inside an open merge whose conflicted files still hold markers runs the environment's proven commit, or `HEAD` when none is proven, in slot `"a"` on the same address; the workspace and its merge stay as they were, and the first start after the merge is resolved runs the workspace again (`sandbox/FR-1593`). `Lagrange.Hosting.site_facts/1` and `/2` name it as `open_merge: %{commit: sha, paths: [path]}`, else `nil` (`sandbox/FR-1594`).
- The `builder_storage` and `gateway` roles' includes hand their role's tag to the tasks they load (`builder_storage`, `gateway_prewarm`), so a converge under that tag runs them (`deployment/FR-444`).
- Depends on `lagrange_boundary` at compile time: the `Lagrange.Hosting` domain, `Lagrange.Hosting.Release` and the install task have Boundary's checks on, no longer opted out, and export the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).
- Each wake is measured from the cold start a request queued to the application's first answer: `[:lagrange, :hosting, :wake, :sandbox_running]` and `[:lagrange, :hosting, :wake, :ready]` carry `duration_ms`, `environment_id`, `cause` (`visitor`, `owed`, `warm`) and `waited`, and a successful `:start` operation record with detail `wake:<cause>` keeps the duration. `Wakes.summary/1` gives the p50 and p95 of the last 7 days and whether the p95 is under the 25 s webhook bound, `Wakes.line/1` its status line (`sandbox/FR-333`, `sandbox/FR-349`).
- A held request to a waking sandbox whose `Accept` does not name `text/html` (a webhook, an API call) is held up to `webhook_hold_ms` (25 s, `LAGRANGE_COLD_START_WEBHOOK_HOLD_MS`) and forwarded to the woken application with its method, headers and body (up to 8 MB); the sender gets the application's own response, or `503` with `Retry-After` at the bound. A browser page keeps the `hold_ms` hold and its `307`; `webhook_hold_ms: 0` keeps the old behavior for every request (`sandbox/FR-348`).
- The gateway sampling round re-warms an evicted always-running sandbox only when it had a request within `:rewarm_visited_within_ms` (24 hours, `LAGRANGE_REWARM_VISITED_WITHIN_HOURS`; `0` re-warms every one as before); any other stays stopped until its next request (`sandbox/FR-347`).
- BREAKING: a host request publishes on `host_requests:<owner_ref>:<project_ref>`, named by `Hosting.host_requests_topic/2`; a subscription spelling `host_requests:<project_ref>` hears nothing (`engine/FR-618`).

- A gateway client's start that a remote gateway has memory for waits while that gateway is at its launch limit, and is no longer placed on the platform host's gateway: a burst of always-running starts filled the platform host and evicted its sandboxes there (`sandbox/FR-337`, `sandbox/FR-343`).
- Eviction never stops a sandbox that started, changed state or served a request within the floor (`:evict_floor_ms`, `LAGRANGE_EVICT_FLOOR_MS`, 5 minutes), whatever `:evict_idle_ms` and `:evict_production_idle_ms` say: with a window of 0 each start stopped the one before it and no site came up. A start that finds nothing past the floor waits for room (`sandbox/FR-325`, `sandbox/FR-329`, `sandbox/FR-336`).
- Every screen the cold start serves for a tenant host (starting, unavailable, not published, the banner on a saved copy), including its tab title, speaks the visitor's language from `Accept-Language` (Russian or English) and carries `vary: accept-language` (`web-shell/FR-1949`).
- `ImageUser` is public: a product starting a sandbox outside `Provision` names the container user with `ImageUser.container_user/1`.
- `Beam.Remote` names the serving account's `known_hosts` and key under `$HOME/.ssh`: inside the release's user namespace ssh reads the home of uid 0, so a remote gateway failed host key verification.
- A gateway runs its launcher inside the gateway account's own user namespace (`lagrange_gateway_userns`, `unshare --user --map-auto --map-root-user`), so `setpriv` can drop each sandbox to its own uid on a rootless gateway, as the platform host does.
- Re-warming an evicted always-running sandbox leaves `:rewarm_spare_mb` (1024) of a gateway free, so a build or a preview someone waits on is not refused for room the re-warm took (`Lagrange.Hosting.Beam.Eviction` config).
- A gateway host may hold a database cluster other than the platform's: the gateway role refuses the `platform` and `tenants` clusters, not every cluster under `/etc/postgresql` (`lagrange_gateway_pg_version`).
- One sandbox stalling on its own `memory.high` no longer refuses every other start. `Slice.pressure/0` leaves a scope at its own throttle line out of the slice's share, which becomes the largest `some avg10` of the other scopes, and takes that scope's `full avg10` off the host's.
- A start or a deploy's build short of memory makes room at once: `Lagrange.Hosting.Beam.Eviction` stops idle on-demand sandboxes of any owner (idle 10 minutes, `:evict_idle_ms`), never visited first and then least recently visited, then idle always-running sandboxes (idle 24 hours, `:evict_production_idle_ms`), the lowest plan first and least recently visited first within a plan, until the placement fits. Nothing is stopped while the request-activity scrape is stale. Each stop's operation record reads `evicted: freed N MB ...` and raises no stop notification. Boot recovery leaves an evicted sandbox stopped; its next request wakes it, and so does the gateway sampling round once a gateway has room for it (`Eviction.rewarm/0`) (`sandbox/FR-325`, `sandbox/FR-329`, `sandbox/FR-334`, `sandbox/FR-336`).
- A sleeping site answers its visitors from a snapshot while it wakes. Before the idle sweep stops a sandbox, `Routing.SnapshotCapture` stores `/` and the same-site pages and assets it links, asked of the sandbox without cookies and kept only when cacheable and cookie-free, as `Routing.PageSnapshot` rows (bounded by `snapshot_max_bytes`, 5 MB, and 10 s); a deployment going live discards them (`sandbox/FR-330`). `Web.ColdStart` answers a cookie-less `GET` or `HEAD` for a captured path with the snapshot (`200`, `Cache-Control: no-store`, `X-Lagrange-Snapshot`, a saved-copy banner, and a script that swaps in the live page and holds a submitted form until it answers) (`sandbox/FR-331`), and holds any other waking request up to `hold_ms` (8000), answering `307` to the same URL once the sandbox runs, at most 32 held per environment (`sandbox/FR-332`). Products generate a migration for the `page_snapshots` table and set `hold_ms: 0` in their test config.
- Production eviction is on by default. `config :lagrange_hosting, evict_production_under_pressure:` (env `LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE`; `false` or `0` turns it off) sets the default, and an operator overrides it per gateway at runtime with `Lagrange.Hosting.set_production_eviction/3` (`Gateway.evict_production`; nil follows the default) (`sandbox/FR-335`). Products generate a migration for `hosting_beam_gateways.evict_production`.
- A deploy's build that finds no room waits for it up to `Placements.admission_wait_ms/0` instead of rolling back, the deployment reading `building` with `waiting_since` and `wait_detail` "waiting for room on the host" while it waits (`sandbox/FR-324`). Products generate a migration for the two `hosting_deployments` columns.

- The edge marks a failed upstream with `X-Lagrange-Upstream-Failed`; the cold-start page reads it and the old `X-Axonn-Upstream-Failed` until 2026-12-31 (`CaddyClient.failed_headers/0`, `platform/FR-274`). The slot route's active health check asks `/_lagrange/serving` (`deployment/FR-234`).

- `Script` keys a sandbox's mix turn on the build directory the command's `MIX_ENV` names: a `MIX_ENV=test` suite and a dev mix command no longer wait on each other, and two commands into one build directory still take turns (`sandbox/FR-312`).
- `MixCommand.command/2`'s skipped-check form runs a task once more with mix's dependency check when it fails the way a build racing another mix fails: a module "is not loaded and could not be found", "Waiting for lock on the build directory", or a compilation error raised by `UndefinedFunctionError`. The step answers the rerun's status and output; any other failure answers its own (`agents/FR-548`).
- `Probe` percent-encodes a route's path before asking it, keeping an escape already in it, so a route outside ASCII such as `/Über-uns` is asked rather than refused by the HTTP client; failures still name the path as written (`sandbox/FR-319`).
### Breaking

- `Lagrange.Hosting.Routing.Verification.attempt/1` is removed with email-domain joining; the module verifies custom domains only.

- A sandbox started through the gateway client, `ExSandbox.Mechanism.Gateway`, is placed like one started in process: it reserves room on the local gateway and records a placement. It was never placed, so a host whose `:beam` stack resolved to the gateway client reserved nothing and took every start. Its placement outlives a platform restart as its sandbox does: boot and each gateway `hello` keep it, and place each running one that has none on the local gateway without the capacity check. After upgrading, a host's running sandboxes reserve their room at the first boot, so new starts wait until a stop frees room.
- A gateway takes at most `:launch_limit` launches at once, 2 unless set and `nil` for none. A launch is an active placement whose record reads `:starting`, or `:running` within ten seconds of its placement, the window the memory stall share averages over. A start past the limit waits for capacity as one with no room does, and a browser run's `admit/3` waits too; a provision is not held. `Placements.room_for?/1` counts the limit. A launch that answers wakes the waits at its window's end (`Placements.launched/1`, `AwaitCapacity.wake_at/1`), and a wait rechecks no later than that end (`Placements.recheck_in/1`). A failed launch frees its slot at once.
- A start waits while the host itself stalls on memory, not only the sandbox slice. `Slice.pressure/0` answers the larger of the slice's `some avg10` and the host's `full avg10` from `/proc/pressure/memory` (the `:host_pressure_path` setting of `Lagrange.Hosting.Beam.Slice`). A host where only some tasks wait keeps taking starts, and a file that cannot be read counts as no stall.
- A gateway's room for placement is counted below its sandbox slice's throttle line, `memory.high`, when the slice has one below `memory.max`. `Slice.read/1` answers `high_bytes` (`nil` for `max` or no file) and `Slice.total_bytes/1` is the total the platform's own host registers with and the five-minute sample follows. A remote launcher's `sample` may send the throttle line as a third field; one that sends two keeps today's total.
- A hosted application repairs itself at its start. After the environment's last deployment went live, and with none under way, the start compiles and runs `mix ash.migrate` before it serves; a migration that fails does not stop the start: the server serves on the database as it was, and once it answers one start record with `failure_detail` `migration_failed` and the end of the output, credentials redacted, joins the site's records (`sandbox/FR-316`, `Lagrange.Hosting.StartRepair`). Migrations get 300 s and the start does not wait for them; a release start migrates under `MIX_ENV=prod`. A compile or launch that fails before the server boots, naming a dependency (`could not compile dependency :x`, `could not find application file: x.app`) removes that dependency's `_build` and runs once more (`sandbox/FR-317`). `MaterializedApp.start_script/2` and `slot_script/3` take `migrate:`.
- The prebuilt set gets a completion marker: `prewarm-build.sh` writes `.complete`, the `cksum` of the set's `mix.lock`, and a workspace copies the set only when the marker matches (`sandbox/FR-318`). An image that bakes its own set must write `cksum <mix.lock >.complete` in it, or its workspaces compile dependencies cold.
- A node runs at most 3 sandbox and application starts at once (`Lagrange.Hosting.StartGate`, `sandbox/FR-313`). A start over the bound waits for a slot, a visitor's wake (priority 1) before a boot recovery's (3) and an application start before a sandbox start, a job's priority number falling by one for each minute it has been queued; after 15 s it snoozes its job, so it stays queued and never fails. Set `LAGRANGE_SANDBOX_START_LIMIT` to change the bound, and `LAGRANGE_SANDBOX_START_MEMORY_FLOOR_MB` to hold starts back while the host's available memory is under it (off unless set); a job queued 5 minutes ago starts through the floor. Each start held back emits `[:lagrange, :hosting, :start_gate, :queued]`, and one that starts through the floor `[:lagrange, :hosting, :start_gate, :floor_passed]`. `ColdStartWorker.request/2` takes `visitor: true`, which the cold-start plug passes: a visitor's start that fails for a host cause goes back to `starting` through `SandboxRecord`'s new `:retry_start`, which clears the failure, and retries with backoff, up to 5 attempts. Other requests keep one attempt. `owed` and `visitor` join the job's uniqueness keys.
- `Placements.admit/3` takes `wait_ms:`, the longest this call waits for room on the local gateway, over the `:admission_wait_ms` setting (15 minutes unless set); `admit/2` waits as before. A caller with a person waiting asks for a short wait and answers `{:error, :no_capacity}` in time.
- A production boot without `LAGRANGE_TENANT_DB_HOST` or `LAGRANGE_TENANT_DB_PORT` fails naming them; it failed later, at the first provision. The tenant host's socket-directory row also reads the former name `<APP>_DB_HOST`, and `LAGRANGE_AI_ANTHROPIC_KEY`, `LAGRANGE_AI_OPENAI_KEY` and `LAGRANGE_AI_GATEWAY_URL` are trimmed.
- The package owns its gateway on the host: an `after_build` step builds the locked gateway release and records the wire versions (`priv/bin/gateway-build.sh`), a `before_cutover` step switches the gateway when the release about to serve needs it and refuses the cutover when no switchable gateway speaks it (`priv/bin/gateway-upgrade.sh`, `deployment/FR-268`, `FR-222`), and `mix host.run gateway` runs `priv/bin/gateway-switch.sh`.
- ex_sandbox moves to `56441af`, gateway wire version 3. A sandbox crosses the gateway socket as a string-keyed map, so a field added to `%ExSandbox.Sandbox{}` no longer breaks a mixed client and gateway. The client offers only 3 and the gateway speaks 3 and 2. A client whose gateway speaks only 2 and 1 answers `{:error, {:gateway_version, %{client: 3, gateway: [2, 1]}}}` at once and logs the refusal once. Switch the gateway first. The `gateway_wire` tier proves the pin against each ref in `ops/baselines/gateway_wire.tsv` in both directions (`hosting/FR-002`).
- A `site.back: <host>` alert resolves 10 minutes after it fires, once its mail and chat post have gone out. It stayed firing until the site's next outage began. Each minute's `CheckApplications` run resolves it, so a host's back alerts left firing by an older release resolve at that run too.
- ex_sandbox moves to `1bd2998`. A sandbox node starts under `LANG=C.UTF-8`, so Elixir no longer warns about a latin1 name encoding on each launch. Docker lists only the containers its owner created, and `listed: false` keeps a sandbox out of `list_running/0`. The gateway release is named from the locked ref, so a product's next release builds `1.10.0-1bd299832fe3` beside the old one.
- The `sandboxes.stranded:` alert counts a `failed` sandbox only when its `failure_reason` is a host cause, one of `ColdStartWorker.host_causes/0` (`sandbox/FR-305`). A sandbox the tenant's application failed, `:application_failed`, kept the alert firing and mailed the operators until the tenant fixed it.
- Hosting sets `lagrange_gateway_unit` to `ex-sandbox-gateway.service`, so `mix host.status` and `mix host.probe` name the gateway's state (`deployment/FR-219`).
- The operators hear of stranded sandboxes. Each minute's `CheckApplications` run counts the sandboxes recorded `failed` and those `starting` for longer than the start's hold, and keeps one alert, `sandboxes.stranded: N failed, M starting for over S s`, firing while either is above zero; it mails the operators and posts to the operator chat like any alert. A change in the counts fires a new alert and zero resolves it (`sandbox/FR-305`). `ApplicationLiveness.hold_ms/0` is new.
- An environment that becomes `:always_running`, on a plan change or any other re-derivation, queues a start of its sandbox when the sandbox is recorded `stopped`. One the idle sweep stopped while it was `:on_demand` stayed stopped after the switch.
- Boot recovery, on boot and on each gateway `hello`, starts again a sandbox recorded `stopped` whose environment is `:always_running`. Nothing started one before: `Reconcile` leaves a stop alone, the relaunch takes only `failed` rows, and the request path wakes a stopped row only for an `:on_demand` environment, so the site answered the fault page until someone started it by hand.
- "sandbox scope peaks cannot be reset on this kernel" logs at info: the fallback to `memory.current` works, so it is not a warning.
- `sandbox_databases` sets the pooler's lookup role from the trimmed secret file value, the one `userlist.txt` presents, and repairs a role that cannot log in with it at PgBouncer's upstream address (`deployment/FR-218`). A host whose role took the file's trailing newline, so that every sandbox login failed, is repaired at its next converge; `--check` shows it as one pending change, and a host in step sees none. The provisioner role's value is trimmed the same way.
- A start refused because a host capability was unavailable, or because no gateway had room, is recorded as `:mechanism_error`, a host cause, with the refusal as its detail. It was `:resource_cap`, the tenant's cause, which no repair pass starts again. Operators get their stranded sandboxes back after upgrading: boot recovery refiles every `failed` record an older release filed that way, keeping its detail, and the request-path repair, `relaunch_report(true)` and the neighbour relaunch then start it (`sandbox/FR-302`).
- A sandbox whose application exits after its start, or does not answer by the end of the start's hold, is recorded `failed` with `:application_failed` and the end of the application's log in `failure_detail` (`sandbox/FR-304`). It stayed `running` before, so the cold-start page said "Waking up" and the restart worker tried again forever. `GatewayBackend.sandbox_report/1` answers `state: :failed` for such a record while its compute runs, and `RestartApplication` records those outcomes as `:application_failed` instead of `:timeout`. `:application_failed` is the tenant's cause, so no repair pass starts the sandbox again. Nothing running counts as an exit only on two polls in a row, so a stop and start by another caller during the hold does not fail a healthy start. `Lagrange.Hosting.Test.Mechanism.on_execute/1` is new.
- An application's start copies each prebuilt dependency and build whole, and only where the workspace has none (`sandbox/FR-303`). The file-by-file merge put the prebuilt manifest beside a workspace's older `ebin` after a lock refresh, and Mix stopped on `does not match the requirement ... got` at every start instead of rebuilding. A workspace an older start merged that way rebuilds the dependency at its next start. `MixCommand`'s `mix deps.get` restores the build manifests it saved only when no dependency's `.hex` or git `HEAD` moved: a dependency fetched under an unchanged lock left its parents' restored builds compiled against the old version.
- Hosting names `ex-sandbox-gateway.service` in `lagrange_descriptor_units`, so `mix host.probe` and the host alert watch the gateway's descriptor headroom (`deployment/FR-213`).
- ex_sandbox moves to `d09d6f4`. The gateway closes a relayed connection once it has been idle, instead of 2 minutes after it opened, so a websocket through the gateway no longer drops at 120 s. The gateway release is named from the locked ref, so a product's next release builds `1.10.0-d09d6f4611bf` beside the old one.
- ash_sandbox comes from git, `FoundryStack/ash_sandbox` at `v0.2.1`, instead of Hex 0.2.0. It adds `:application_failed` to the closed `failure_reason` set of `SandboxRecord` and `OperationRecord`.
- ex_sandbox moves to `827dbad`. The gateway closes the descriptor of every socket it adopts with `{:fd, fd}`, through a keeper process that closes it when the socket goes down, so a killed relay or acceptor gives its descriptors back too. Its accept loops and its resolver back off on `:emfile` instead of exiting or spinning. The gateway at `d7776fe` leaked one descriptor per forward and refused every forward once it reached its limit.
- The `gateway` role's ruleset accepts loopback ahead of the conntrack rules, as the product ruleset does (`deployment/FR-215`). Behind them, an idle loopback connection's FIN read as invalid and was dropped. A gateway host takes it at its next converge.
- The platform answers what a product asked a sandbox library (`platform/FR-133`): `Lagrange.Hosting.container_runtime_available?/0`, `allowlist_refusal_message/1`, `rehearsal_placeholder/0`, the `sandbox_status` type, `Lagrange.Hosting.Egress.parse/1` and `Lagrange.Hosting.Registry.resolve/1`, so `:sandbox_mechanisms` names a stack's mechanism `:beam`, `:gateway` or `:docker`. The extension's rows carry `LAGRANGE_SANDBOX_MECHANISMS`, `LAGRANGE_SANDBOX_GATEWAY_SOCKET`, `LAGRANGE_SANDBOX_TOOLCHAIN`, `LAGRANGE_SANDBOX_PREWARM` and `LAGRANGE_BROWSER_ROOT` (`Lagrange.Hosting.SandboxSettings`); a product drops its `config :ex_sandbox` lines. The `XDG_RUNTIME_DIR` fallback for the gateway socket is gone: the host playbook writes the variable.
- `Lagrange.Hosting.SandboxProbe` is the sandbox launch probe (`deployment/FR-232`), and `builder_platform`'s probe unit evaluates `Lagrange.Hosting.SandboxProbe.run()`. `<Product>.Release.probe_sandbox/0` is deprecated: nothing calls it once the playbook is regenerated, and a product deletes it at its next pin.
- `Lagrange.Hosting.SandboxProbe.run_capabilities/0` is the host capability report (`deployment/FR-233/S2`) that `mix host.probe --capabilities` prints; a product's `ops/host/probe.sh` is unneeded and goes at its next pin.
- `Lagrange.Hosting.Test.Mechanism.sandbox/1` builds the sandbox a test hands the double, which answers `call/5` in the test's node (`testing/FR-1030`).
- ex_sandbox moves to `85ac91c`. The gateway closes the descriptor of every socket it adopts with `{:fd, fd}`, and its accept loops back off on `:emfile` instead of exiting. The gateway at `d7776fe` leaked one descriptor per forward and refused every forward once it reached its limit.
- The `registry` role is gone. Its Caddy snippet had no import since the private-registry releases retired, and nothing read the package or its key. A product drops it from `site.yml` at `mix lagrange.host.playbook`; a host keeps the inert files until an operator removes them (`deployment/FR-196`).
- The hosting extension's rows carry `former:`, and its `AXONN_` window rows are named owners of the old names (`deployment/FR-099`).
- Under `Mix.env() == :test`, `Lagrange.Hosting.Extension.suite/0` names `Lagrange.Hosting.Suite.SandboxReaper` and `Lagrange.Hosting.Suite.DatabaseSweeper` (`testing/FR-922`). Each removes only what an exited run of the same worktree marked (`Lagrange.Hosting.Suite.RunMark`); `reap_stale!/1` drops `:older_than_seconds`, `:storage_root` and `:exists?`.
- `DataStore.create/2` emits `[:lagrange, :hosting, :data_store, :creating]` before it asks the server for a database.
- A generated app gets `LAGRANGE_DB_*`, `LAGRANGE_AI_*`, `LAGRANGE_SECRET_KEY_BASE`, `.lagrange-*.env`, `lagrange.yaml` and `lagrange-slot=`; the old names are written or read beside them (`deployment/FR-121`).
- `FullstackImage.image/0` names the image `<product_slug>-sandbox-fullstack`.
- The manifest publishes `lagrange_pgb_socket_dir`, `lagrange_pgb_port` and
  `lagrange_provisioner_role`, which a product's release environment template
  reads from outside `sandbox_databases`' private scope; run
  `mix lagrange.host.playbook` to take them.
- `sandbox_prewarm` reads `mix.exs` and `mix.lock` on the controller, at
  `lagrange_prewarm_source`, in place of `lagrange_prewarm_sources` on the host,
  and `prewarm-build.sh` takes them as `MIX_EXS_BASE64` and `MIX_LOCK_BASE64`.
  The stamp keeps its format, so a current set is not rebuilt. A gateway no
  longer stages the inputs; `lagrange_gateway_prewarm.staging` is unused.
- The sandbox slice defaults to `<product>-sandbox.slice`, and the slice's
  local path follows the configured name; `:slice` and `:path` still override.

- `builder_platform`'s probe unit names the product from `lagrange_product` and
  `lagrange_release_module`, and `builder_storage` calls `lagrange-as`. A
  product on this role needs `<Product>.Release.probe_sandbox/0`.
- `Lagrange.Hosting.ApplicationEnv.install/2` writes
  `LAGRANGE_PREVIEW_FRAME_ANCESTORS` and `AXONN_PREVIEW_FRAME_ANCESTORS` from the new
  `Routing.Origin.studio_origins/0`, so the studio can still frame a generated
  app whose own default is now `'self'`.
- Hosting's tests run the engine's fixture product: its test config names
  `Lagrange.Engine.Test.FixtureProduct.Pipelines` and the platform's engine
  ports, so `given: [:run]` works in a hosting test (`testing/FR-312`).
- `Lagrange.Hosting.Test.Mechanism` ships in `lib/` (test env only): an
  owner-scoped sandbox mechanism double, `:healthy`, `:failing` or
  `:healing`, installed with `install/2` or `given: [:sandbox]`; an
  environment generated with no registered stack installs it
  (`testing/FR-311`).
- `Lagrange.Hosting.Test.Generators` ships in `lib/` (test env only):
  `project/1`, `environment/1`, `artifact/1` and `deployment/1`, and the
  `given:` names `:project`, `:environment` and `:deployment` (`testing/FR-310`).
- Hosting reads the kernel keys it uses, `token_signing_secret`, `product`
  and `Lagrange.Platform`'s `pubsub`, under `config :lagrange_kernel`; the
  `:lagrange_platform` ones are read until 2026-12-31 (`platform/FR-068`).
- `mix igniter.install lagrange_hosting` registers `Lagrange.Hosting.Extension`
  in the product; name the product's port in its `options:`
  (`platform/FR-074`).
- `lagrange_browser` is named with `env: Mix.env()` like its sibling path
  deps, so a product naming it the same way resolves without a conflict.
- Host roles move here from `lagrange_host` and axonn (`deployment/FR-095`):
  `gateway`, `builder_storage`, `sandbox_prewarm`, `builder_platform`,
  `registry`, and the sandbox parts of `confinement` (`sandbox_confinement`)
  and `databases` (`sandbox_databases`). They run when the product registers
  `Lagrange.Hosting.Extension`; the `gateway` Molecule scenario moves with
  them.

### Breaking

- `lagrange_hosting/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.Hosting.Extension.suite/0` exists only under `Mix.env() == :test`.
- `Lagrange.Hosting.ApplicationSecret.platform_prefix/0` becomes `platform_prefix/1`, which answers which of the platform's prefixes a name begins with, or `nil`, since a stored name may begin with `LAGRANGE_` or the old one.

## 0.1.0

- The package: hosting moves out of axonn as `Lagrange.Hosting.*`, registered
  through `Lagrange.Hosting.Extension` with a `Lagrange.Hosting.Product` port
  (`platform/FR-034`).
- Configuration moves from `config :axonn` to `config :lagrange_hosting`, and
  telemetry events from `[:axonn, ...]` to `[:lagrange, ...]`.
- Migration templates rename the stored job and outbox names.
