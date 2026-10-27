# The files each framework seam rule permits, and the modules that declare
# telemetry events, read by Ops.Gates.SourceRules.seam/1 (`testing/FR-026`); a
# reason, where a file has one, says why it may.
%{
  "repository_writers" => [
    "packages/lagrange_platform/lib/lagrange/storage/workspace/session.ex"
  ],
  "one_metering_seam" => [
    "packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex"
  ],
  "one_webauthn_seam" => [
    "packages/lagrange_platform/lib/lagrange/passkeys.ex"
  ],
  "http_seam" => %{
    "packages/lagrange_platform/lib/lagrange/http.ex" =>
      "the service seam: one timeout, one body cap and one error shape for " <>
        "every port's Http adapter",
    "packages/lagrange_platform/lib/lagrange/storage/objects.ex" =>
      "speaks S3 through ReqS3's signing steps; the store is this " <>
        "platform's own bucket, not a service a person names",
    "apps/axonn/lib/axonn/routing/caddy_client.ex" =>
      "writes routes to the edge proxy's admin API over a unix socket, which " <>
        "Finch dials and Lagrange.Http's options do not; it is this platform's " <>
        "own proxy, not an outside service",
    "apps/axonn/lib/mix/tasks/axonn.design.refresh_font_catalog.ex" =>
      "an operator's mix task that refreshes a checked-in catalog; it never " <>
        "runs in the product",
    "apps/axonn/lib/mix/tasks/design.vendor_tailwind.ex" =>
      "an operator's mix task that vendors a pinned build into the tree; it " <>
        "never runs in the product",
    "packages/lagrange_site/lib/lagrange_site/fetch.ex" =>
      "the seam itself: it connects to the address `Address.resolve/2` " <>
        "returned, follows redirects by hand and caps the body",
    "apps/axonn/lib/axonn/hosting/probe.ex" =>
      "polls a generated app this platform is running on loopback; it is a " <>
        "readiness gate, not a reference fetch, and no designer names its address",
    "packages/lagrange_model_access/lib/lagrange/model_access/api/provider/anthropic.ex" =>
      "streams the model's reply as server-sent events while it arrives, " <>
        "which Lagrange.Http's capped body cannot",
    "packages/lagrange_ai/lib/lagrange_ai/gateway.ex" =>
      "a tenant application's client of the platform's gateway; an " <>
        "installable package may not depend on Lagrange.Http (`platform/FR-011`)",
    "packages/lagrange_payments/lib/lagrange_payments/http.ex" =>
      "a tenant application's seam to its payment provider, with its own " <>
        "body cap; an installable package may not depend on Lagrange.Http (`platform/FR-011`)"
  },
  "one_prose_payload" => [
    "packages/lagrange_engine/lib/lagrange/engine/roles/model/prose.ex"
  ],
  "pipeline_readers" => [
    "apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex",
    "apps/axonn/lib/axonn/studio/workers/start_held_brief_worker.ex",
    "packages/lagrange_engine/lib/lagrange/engine/atlas.ex",
    "packages/lagrange_engine/lib/lagrange/engine/atlas/live.ex",
    "packages/lagrange_engine/lib/lagrange/engine/changes/tell_phase_of_expiry.ex",
    "packages/lagrange_engine/lib/lagrange/engine/conversation.ex",
    "packages/lagrange_engine/lib/lagrange/engine/pause.ex",
    "packages/lagrange_engine/lib/lagrange/engine/pipeline.ex",
    "packages/lagrange_engine/lib/lagrange/engine/profiles/defaults.ex",
    "packages/lagrange_engine/lib/lagrange/engine/profiles/subjects.ex",
    "packages/lagrange_engine/lib/lagrange/engine/prompt.ex",
    "packages/lagrange_engine/lib/lagrange/engine/prompt/subject.ex",
    "packages/lagrange_engine/lib/lagrange/engine/restore.ex",
    "packages/lagrange_engine/lib/lagrange/engine/routes/check.ex",
    "packages/lagrange_engine/lib/lagrange/engine/run_workspace.ex",
    "packages/lagrange_engine/lib/lagrange/engine/stage_tools.ex"
  ],
  "raw_ecto" => %{
    "apps/axonn_web/lib/axonn_web/plugs/health.ex" =>
      "`SELECT 1` against the platform repo is the health answer; it reads no resource",
    "apps/axonn/lib/axonn/studio/organization.ex" =>
      "usage analytics sum consumption per day, run and model with a GROUP BY " <>
        "and filtered aggregates, which an Ash read cannot spell; the query names " <>
        "the scope's tenant itself",
    "apps/axonn/lib/axonn/hosting/workers/await_capacity.ex" =>
      "finds and wakes its own queued `Oban.Job` rows (`Oban.retry_all_jobs/1` " <>
        "takes an Ecto query); no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/capture/runs.ex" =>
      "cancels a run's queued stage jobs with `Oban.cancel_all_jobs/1`, which " <>
        "takes an Ecto query; no Ash resource owns `oban_jobs`",
    "packages/lagrange_platform/lib/lagrange/platform_migrations.ex" =>
      "reads the repo's migration config and inserts split parts' versions into " <>
        "`schema_migrations`, which `Ecto.Migrator` owns and no Ash resource does",
    "packages/lagrange_platform/lib/lagrange/metering/actions/run_spend.ex" =>
      "one aggregate over a run's consumption records and its stages' open " <>
        "reservations; no Ash aggregate spans the two domains",
    "packages/lagrange_platform/lib/lagrange/metering/metering.ex" =>
      "`platform_tokens_by_tenant/1` sums a page of tenants, each over its own " <>
        "period, grouped by tenant in one statement; an Ash aggregate cannot group",
    "packages/lagrange_engine/lib/lagrange/engine/evals/experiments/figures.ex" =>
      "`runs/1` reads an experiment's finished runs with each one's engine-wall " <>
        "flag and summed cost, grouped by run in one statement; an Ash read " <>
        "cannot sum another domain's rows per row",
    "packages/lagrange_engine/lib/lagrange/engine/evals/experiments/results.ex" =>
      "each arm's duration percentiles and wall counts by code, grouped by arm " <>
        "in one statement each; an Ash aggregate cannot group",
    "packages/lagrange_engine/lib/lagrange/engine/validations/declared_by.ex" =>
      "reads one run's pipeline column inside a child row's validation; " <>
        "an Ash read there would run the run's policies under the child's actor",
    "packages/lagrange_platform/lib/lagrange/tenancy/workers/backfill_content_key.ex" =>
      "fills tenant_id on run child tables in 5,000-row UPDATE ... FROM batches; " <>
        "no Ash action expresses a set-based update across a join",
    "packages/lagrange_engine/lib/lagrange/engine/atlas/live.ex" =>
      "counts `Oban.Job` rows per queue and state for the live atlas; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_engine/lib/lagrange/engine/performance/percentile.ex" =>
      "an `AshPostgres.CustomAggregate`, whose callback returns an `Ecto.Query.dynamic` " <>
        "by contract; the aggregate itself is declared on the resource",
    "packages/lagrange_engine/lib/lagrange/engine/performance.ex" =>
      "runs the performance page's grouped percentile reads with a timeout; " <>
        "no Ash aggregate groups by a column, and one aggregate per group grew " <>
        "the statement past 100 KB",
    "packages/lagrange_engine/lib/lagrange/engine/performance/roles.ex" =>
      "per-role percentiles in one GROUP BY over a query compiled from an Ash " <>
        "filter via `Ash.Query.data_layer_query/1`; no Ash aggregate groups by a column",
    "packages/lagrange_engine/lib/lagrange/engine/performance/stages.ex" =>
      "per-role (and per-digest) stage figures in one GROUP BY over queries " <>
        "compiled from Ash filters via `Ash.Query.data_layer_query/1`; no Ash " <>
        "aggregate groups by a column",
    "packages/lagrange_engine/lib/lagrange/engine/teardown.ex" =>
      "cancels `Oban.Job` rows by `args->>'run_id'`; no Ash resource owns `oban_jobs`",
    "packages/lagrange_platform/lib/lagrange/tenancy/fair_engine.ex" =>
      "an `Oban.Engine` implementation; it is Oban's own job table",
    "apps/axonn/lib/axonn/hosting/workers/request_activity_scrape_worker.ex" =>
      "reads and writes `Oban.Job.meta`, the previous pass's state",
    "packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex" =>
      "writes its wait counter into `Oban.Job.meta`",
    "apps/axonn/lib/axonn/design/stage_jobs.ex" =>
      "reads a capture's `Oban.Job` rows by `args->>'capture_id'` for stage times; " <>
        "no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/capture/stages.ex" =>
      "cancels a page's unfinished `Oban.Job` rows by `args->>'page_id'` and " <>
        "`args->>'pass'`; no Ash resource owns `oban_jobs`",
    "apps/axonn/lib/axonn/design/workers/layout_repair_worker.ex" =>
      "`pending?/1` reads incomplete `Oban.Job` rows by `args->>'variant_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_platform/lib/lagrange/tenancy/purge.ex" =>
      "counted batched DELETEs of a finalized organization's rows; each WHERE " <>
        "is compiled from an Ash filter via `Ash.Query.data_layer_query/1`, " <>
        "plus one migration ledger table no resource owns",
    "apps/axonn/lib/axonn/hosting/reencrypt_credentials.ex" =>
      "rewrites the raw ciphertext of every `AshSandbox.EncryptedSecret` column " <>
        "in one transaction per table; an Ash read decrypts under the current key " <>
        "only, and an update would run each resource's actions over a key rotation",
    "apps/axonn/lib/axonn/release/rehearsal_export.ex" =>
      "rewrites every text column of a scratch restore of the platform database " <>
        "by catalog introspection and scans it for host secrets; no Ash action " <>
        "can run over rows the export must not validate",
    "apps/axonn/lib/axonn/hosting/reap_storage.ex" =>
      "a counted DELETE of settled `OrphanedStore` rows; the resource " <>
        "deliberately declares no read that could own the filter (see its moduledoc)",
    "packages/lagrange_platform/lib/lagrange/tenancy/changes/hold_provision_claim.ex" =>
      "clears a claim column after the transaction without running the " <>
        "tenant's update validations; a failure is logged and swallowed",
    "apps/axonn/lib/axonn/design/skills/default.ex" =>
      "`Repo.transaction` around Ash actions; `Ash.transact/3` would wrap " <>
        "`{:skill_not_shipped, name}` in `Ash.Error.Unknown` for callers that match on it",
    "packages/lagrange_engine/lib/lagrange/engine/changes/name_a_settled_call.ex" =>
      "reads the `name` an earlier `:tool_call` row carried, matched on " <>
        "`payload->>'tool_use_id'`, from inside `RunEvent`'s own create change; " <>
        "the keys are jsonb, not attributes, so an Ash read would carry the same " <>
        "SQL as a fragment",
    "packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex" =>
      "`Repo.transaction` around a lease release and its settle job's insert, " <>
        "so neither lands without the other",
    "packages/lagrange_platform/lib/lagrange/advisory_lock.ex" =>
      "takes `pg_advisory_xact_lock` inside a transaction; the lock is a " <>
        "PostgreSQL primitive with no rows and no resource to own it",
    "apps/axonn/lib/axonn/build/first_pass.ex" =>
      "a read-only share over `engine_stages` with a subquery anti-join; " <>
        "an operator report, no row is loaded",
    "apps/axonn/lib/axonn/build/run_snapshot.ex" =>
      "counts a read run's tool calls by stage and tool name, and sums its " <>
        "consumption by stage and unit, each in one grouped statement; an Ash " <>
        "aggregate cannot group, and one per key is the 2026-10-23 outage's shape",
    "apps/axonn/lib/axonn/build/hand_written.ex" =>
      "a read-only report over `engine_run_events` and `engine_stages` " <>
        "selecting two columns of an unbounded window, which no read action returns",
    "packages/lagrange_engine/lib/lagrange/engine/workers/raw_capture_sweep_worker.ex" =>
      "a counted DELETE of old executor recordings with a correlated anti-join " <>
        "against `record` replay pairs; no Ash bulk destroy expresses the `exists`",
    "apps/axonn/lib/axonn/studio/workers/send_held_brief_now_worker.ex" =>
      "reads this worker's live `Oban.Job` rows by `args->>'thread_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_engine/lib/lagrange/engine/flow/resume.ex" =>
      "reads the executing flow-step `Oban.Job` rows a restart interrupted, by " <>
        "`attempted_at` and `args->>'flow'`; no Ash resource owns `oban_jobs`",
    "packages/lagrange_engine/lib/lagrange/engine/flow/stranded.ex" =>
      "reads the run ids of live flow-step `Oban.Job` rows by `args->>'run_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_observability/lib/lagrange/observability/queue_depth.ex" =>
      "one grouped count of waiting `Oban.Job` rows per queue and state for the " <>
        "queue-depth poller; no Ash resource owns `oban_jobs`",
    "packages/lagrange_platform/lib/lagrange/tenancy/workers/resume_suspended_jobs.ex" =>
      "retries a tenant's `Oban.Job` rows a suspension cancelled, by `args->>'tenant_id'` " <>
        "and the last error, with `Oban.retry_all_jobs/2`; no Ash resource owns `oban_jobs`",
    "apps/reelsberry/lib/reelsberry/media/queue.ex" =>
      "reads a command step's `Oban.Job` row by `args->>'run_id'` and `args->>'role'` " <>
        "to report `waiting`; no Ash resource owns `oban_jobs`"
  },
  "read_then_filter" => %{
    "packages/lagrange_app/lib/lagrange_app/probe.ex" =>
      "the probe seeds a generated app's resource it knows only at run time; " <>
        "`Enum.filter/2` keeps the visitor's own row without assuming the " <>
        "resource's read action takes a filter",
    "apps/axonn/lib/axonn/design/invariants/capture_disagrees_with_run.ex" =>
      "`Enum.filter/2` compares each capture with its run, which the engine " <>
        "owns and the capture names by id only; no relationship crosses",
    "apps/axonn/lib/axonn/design/capture/effects/remove_agent_output.ex" =>
      "`Enum.filter/2` keeps the passes whose transcript the object store " <>
        "just deleted; that is a side effect per row, not a condition the " <>
        "query can hold",
    "packages/lagrange_engine/lib/lagrange/engine/evals/experiments/start.ex" =>
      "the read locks every experiment sharing a route, live or not, so two " <>
        "starts serialize; only then is the live one picked out",
    "packages/lagrange_engine/lib/lagrange/engine/stage_tools.ex" =>
      "`Enum.filter/2` keeps the run's stages before this one from the " <>
        "run's own stage list, which the code interface reads whole",
    "apps/axonn/lib/axonn/studio/design_flow/handoff.ex" =>
      "the query keeps only the variant's `:streaming` revisions; " <>
        "`Recorder.live?/1` then asks the lane `Registry` whether one is " <>
        "still recording, which the data layer cannot see",
    "apps/axonn/lib/axonn/hosting/reconcile.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:mark_failed` updates succeeded; nothing is filtered out",
    "apps/axonn/lib/axonn/hosting/reap_storage.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:release` updates succeeded; nothing is filtered out"
  },
  "req_through_http" => [
    "packages/lagrange_platform/lib/lagrange/http.ex",
    "packages/lagrange_site/lib/lagrange_site/fetch.ex",
    "packages/lagrange_platform/lib/lagrange/storage/objects.ex",
    "apps/axonn/lib/axonn/hosting/probe.ex",
    "apps/axonn/lib/mix/tasks/axonn.design.refresh_font_catalog.ex",
    "apps/axonn/lib/mix/tasks/design.vendor_tailwind.ex",
    "apps/axonn/lib/axonn/hosting/ai_gateway.ex",
    "packages/lagrange_model_access/lib/lagrange/model_access/api/provider/anthropic.ex",
    "packages/lagrange_ai/lib/lagrange_ai/gateway.ex",
    "packages/lagrange_payments/lib/lagrange_payments/http.ex"
  ],
  "no_runtime_atoms" => %{
    "apps/axonn/lib/axonn/design/catalog.ex" =>
      "the package names come from the compiled catalog, a closed set",
    "apps/axonn/lib/axonn/design/materializer.ex" =>
      "the web module is named from the one fixed app name",
    "apps/axonn/lib/axonn/design/materializer/bind.ex" =>
      "the web module is named from the one fixed app name",
    "apps/axonn/lib/axonn/studio/conversation/destination/application.ex" =>
      "the size is one of the compiled routes' keys",
    "apps/axonn/lib/axonn/studio/organization.ex" =>
      "names a query's columns by their position, a small bounded set",
    "apps/axonn/lib/axonn/studio/source_edit/canvas_op.ex" =>
      "the guard admits two literal kinds",
    "apps/axonn_admin/lib/axonn_admin_web/product/template_live/version.ex" =>
      "every caller passes a literal key",
    "apps/axonn_web/lib/axonn_web/application.ex" =>
      "names the endpoint's guard module once at boot",
    "apps/axonn_web/lib/axonn_web/live/studio/composer_pane.ex" =>
      "every caller passes a literal setting name",
    "packages/gatehouse/lib/gatehouse/compile_connected.ex" =>
      "a gate tool: names apps of the checked-out tree, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/contexts.ex" =>
      "a gate tool: names modules the scanned source declares, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/references.ex" =>
      "a gate tool: names modules the scanned source references, in a mix run",
    "packages/gatehouse/lib/gatehouse/mutation/scope.ex" =>
      "a gate tool: names functions an operator lists, in a mix run",
    "packages/gatehouse/lib/gatehouse/package_surface.ex" =>
      "a gate tool: names modules the scanned packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/package_surface/api.ex" =>
      "a gate tool: names modules the scanned packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/affected.ex" =>
      "a gate tool: names test partitions of the tree, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/closure.ex" =>
      "a gate tool: names modules the scanned tests reference, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/quarantine.ex" =>
      "a gate tool: names test kinds of the tree, in a mix run",
    "packages/gatehouse/lib/mix/tasks/gatehouse.run.ex" =>
      "a mix task: the gate name an operator types, once per run",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_refs.ex" =>
      "a gate tool: names modules the specs cite, in a mix run",
    "packages/lagrange_admin_kit/lib/lagrange_admin_web/pages.ex" =>
      "names the admin's compiled live resources, a closed set",
    "packages/lagrange_admin_kit/lib/lagrange_admin_web/product_admin/info.ex" =>
      "names the product's compiled resources, a closed set",
    "packages/lagrange_ai/lib/mix/tasks/lagrange_ai.install.assistant.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_ai/lib/mix/tasks/lagrange_ai.install.chat.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_app/lib/lagrange_app/naming.ex" =>
      "names the generated app's own modules from its one app name",
    "packages/lagrange_app/lib/lagrange_app/probe.ex" =>
      "names the generated app's own modules from its one app name",
    "packages/lagrange_app/lib/lagrange_app/wiring.ex" =>
      "names the generated app's own modules from its one app name",
    "packages/lagrange_engine/lib/lagrange/engine/explain.ex" =>
      "names the compiled contexts' modules, a closed set",
    "packages/lagrange_engine/lib/lagrange/engine/performance/runs.ex" =>
      "names a metric per compiled cause, a closed set",
    "packages/lagrange_engine/lib/lagrange/engine/performance/stages.ex" =>
      "names a metric per compiled role and figure, a closed set",
    "packages/lagrange_engine/lib/lagrange/engine/performance/walls.ex" =>
      "names a metric per compiled role, code and figure, a closed set",
    "packages/lagrange_engine/lib/lagrange/engine/roles/method.ex" =>
      "names the sections of a role's checked-in method file",
    "packages/lagrange_engine/lib/lagrange/engine/run_facts_move.ex" =>
      "names the compiled fact columns, a closed set",
    "packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex" =>
      "names a supervisor per configured pipeline and stage, a closed set",
    "packages/lagrange_gen/lib/lagrange_gen.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_gen/lib/lagrange_gen/forms.ex" =>
      "a generator: names the app's own form modules, in a mix run",
    "packages/lagrange_gen/lib/lagrange_gen/samples.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex" =>
      "a generator check: names modules the scanned tests alias, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.acceptance.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.cart.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.contact.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.entity.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.field.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.operation.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.owner_area.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.page.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.relation.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_model_access/lib/lagrange/model_access/backend.ex" =>
      "names a backend per compiled provider, a closed set",
    "packages/lagrange_model_access/lib/lagrange/model_access/media.ex" =>
      "names a backend per compiled provider, a closed set",
    "packages/lagrange_payments/lib/mix/tasks/lagrange_payments.install.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_platform/lib/lagrange/accounts/organization_creation.ex" =>
      "names a refusal per tenant state, a closed enum",
    "packages/lagrange_platform/lib/lagrange/passkeys/strategy/transformer.ex" =>
      "a Spark transformer: names an action per declared strategy, at compile time",
    "packages/lagrange_resource/lib/lagrange/resource/effects/check.ex" =>
      "a compile-time check: names modules the resource's source aliases",
    "packages/lagrange_web_kit/lib/lagrange_web/shell/wording.ex" =>
      "every caller passes literal keys"
  },
  "owner_lookup_confined" => [
    "packages/lagrange_resource/lib/lagrange/owner.ex"
  ],
  "telemetry_declared" => [
    Lagrange.Accounts.Telemetry,
    Axonn.Routing.Telemetry,
    Axonn.Studio.Telemetry,
    Lagrange.Tenancy.Telemetry,
    Axonn.Hosting.Telemetry,
    Lagrange.Engine.Telemetry,
    Axonn.Design.Lanes,
    Axonn.Studio.Workspace.Watcher,
    Lagrange.Metering.Workers.MeteringWriter,
    Lagrange.Observability.Health,
    Lagrange.Observability.Catalog,
    Axonn.Routing.Verification,
    LagrangeWeb.Shell.CapabilityTier,
    LagrangeWeb.Interaction.Telemetry,
    AxonnWeb.Live.Studio.Derived,
    AxonnWeb.OpenDesignController,
    LagrangeWeb.Shell.Redraw
  ]
}
