# The files each source rule permits, and the modules that declare telemetry
# events, read by Gatehouse.SourceRules.seam/2 through `source_rules: [seams:]`
# in .gatehouse.exs (`testing/FR-026`); a reason, where a file has one, says
# why it may. A test-hygiene row is keyed by its rule's name.
%{
  "repository_writers" => [
    "packages/lagrange_storage/lib/lagrange/storage/workspace/session.ex"
  ],
  "one_metering_seam" => [
    "packages/lagrange_model_access/lib/lagrange/model_access/cli/invoke.ex"
  ],
  "one_webauthn_seam" => [
    "packages/lagrange_kernel/lib/lagrange/passkeys.ex"
  ],
  # Test files that started a child mix or elixir before the rule; each is
  # converted to Gatehouse.Tests.ChildEnv.env/1 when next touched, and the
  # rule names a row whose file has no bare run left.
  "child_run_env" => [
    "ops/test/boundary_packages_test.exs",
    "ops/test/gates/runs_test.exs",
    "ops/test/noop_compile_test.exs",
    "ops/test/recorded_suites_test.exs",
    "ops/test/support/scratch_product.ex",
    "ops/test/tier_lanes_test.exs",
    "ops/test/tier_preflight_test.exs",
    "packages/gatehouse/test/gatehouse/base_ref_test.exs",
    "packages/gatehouse/test/gatehouse/base_source_test.exs",
    "packages/gatehouse/test/gatehouse/bookkeeping_test.exs",
    "packages/gatehouse/test/gatehouse/boundary_adopt_test.exs",
    "packages/gatehouse/test/gatehouse/capped_heap_test.exs",
    "packages/gatehouse/test/gatehouse/ceiling_test.exs",
    "packages/gatehouse/test/gatehouse/events_hygiene_test.exs",
    "packages/gatehouse/test/gatehouse/gate_slot_bundle_test.exs",
    "packages/gatehouse/test/gatehouse/gate_slot_heavy_route_test.exs",
    "packages/gatehouse/test/gatehouse/gate_slot_offload_test.exs",
    "packages/gatehouse/test/gatehouse/gates_base_refresh_test.exs",
    "packages/gatehouse/test/gatehouse/gates_beside_test.exs",
    "packages/gatehouse/test/gatehouse/gates_fix_test.exs",
    "packages/gatehouse/test/gatehouse/gates_test.exs",
    "packages/gatehouse/test/gatehouse/gates_tree_pass_test.exs",
    "packages/gatehouse/test/gatehouse/githooks_pre_commit_test.exs",
    "packages/gatehouse/test/gatehouse/heavy_cancel_test.exs",
    "packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs",
    "packages/gatehouse/test/gatehouse/heavy_run_test.exs",
    "packages/gatehouse/test/gatehouse/heavy_seat_test.exs",
    "packages/gatehouse/test/gatehouse/heavy_supersede_test.exs",
    "packages/gatehouse/test/gatehouse/lane_gate_keepalive_test.exs",
    "packages/gatehouse/test/gatehouse/pass_line_test.exs",
    "packages/gatehouse/test/gatehouse/run_listing_test.exs",
    "packages/gatehouse/test/gatehouse/runners_test.exs",
    "packages/gatehouse/test/gatehouse/source_rules/telemetry_test.exs",
    "packages/gatehouse/test/gatehouse/step_key_reuse_test.exs",
    "packages/gatehouse/test/gatehouse/step_key_test.exs",
    "packages/gatehouse/test/gatehouse/tests/flake_events_test.exs",
    "packages/gatehouse/test/gatehouse/tests/lane_partition_env_test.exs",
    "packages/gatehouse/test/gatehouse/tests/lanes_build_lock_test.exs",
    "packages/gatehouse/test/gatehouse/tests/partition_report_test.exs",
    "packages/gatehouse/test/gatehouse/tests/prediction_test.exs",
    "packages/gatehouse/test/gatehouse/tests/quarantine_test.exs",
    "packages/gatehouse/test/gatehouse/tests/red_stop_test.exs",
    "packages/gatehouse/test/gatehouse/tests/risk_order_test.exs",
    "packages/gatehouse/test/gatehouse/tests/step_queue_test.exs",
    "packages/gatehouse/test/gatehouse/tests/suite_checks_test.exs",
    "packages/gatehouse/test/gatehouse/tier_test.exs",
    "packages/gatehouse/test/gatehouse/usage_rules_test.exs",
    "packages/gatehouse/test/mix/tasks/gatehouse_install_phoenix_settings_test.exs",
    "packages/gatehouse/test/support/heavy_queue_fixture.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/approve_amendment_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/approve_guard_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/friction_record_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/refusal_fix_test.exs",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/status_agent_test.exs",
    "packages/gatehouse_openspec/test/task_commit_test.exs",
    "packages/lagrange_canvas/test/fold_prefix_test.exs",
    "packages/lagrange_gen/test/lagrange_gen/domain_boundary_test.exs",
    "packages/lagrange_gen/test/lagrange_gen/fetch_locked_test.exs",
    "packages/lagrange_gen/test/lagrange_gen/fresh_entity_gates_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_deadline_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_exit_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_linked_deps_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_pushed_ref_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_root_pin_test.exs",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_test.exs",
    "packages/lagrange_host/test/host_deploy_test.exs",
    "packages/lagrange_host/test/slot_rpc_test.exs",
    "packages/lagrange_hosting/test/lagrange/hosting/preview_frame_test.exs",
    "packages/lagrange_kernel/test/lagrange/dotenv_test.exs",
    "packages/lagrange_kernel/test/lagrange/product/upgrade_root_pin_test.exs",
    "packages/lagrange_loop/test/lagrange/loop/pin_raise_test.exs",
    "packages/lagrange_loop/test/lagrange/loop/rehearsal_scratch_mix_test.exs",
    "packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs",
    "packages/lagrange_test_kit/test/lagrange_test_kit/product_migrations_test.exs",
    "packages/lagrange_test_kit/test/lagrange_test_kit/start_split_test.exs",
    "packages/lagrange_test_kit/test/lagrange_test_kit/watchdog_test.exs",
    "packages/lagrange_test_kit_web/test/lagrange/test_kit/product_build_test.exs",
    "packages/lagrange_web_kit/test/lagrange_web_kit/build_path_test.exs",
    "packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_sources_test.exs",
    "packages/visitor_sign_in/test/visitor_sign_in/store_ecto_guard_test.exs"
  ],
  "async_commit" => %{
    "packages/lagrange_kernel/test/promoted/run_the_serial_tests_async/committing_tenant_test.exs" =>
      "proves testing/FR-083: a committing test beside async sandboxed tests",
    "packages/lagrange_test_kit/test/examples/committing_jobs_test.exs" =>
      "the kit's example of testing/FR-083, async like every example; nothing in its repo reads across tenants",
    "packages/lagrange_test_kit/test/examples/committing_tenant_test.exs" =>
      "the kit's example of testing/FR-083, async like every example; nothing in its repo reads across tenants"
  },
  "http_seam" => %{
    "packages/lagrange_host/lib/mix/tasks/services.outdated.ex" =>
      "an operator's mix task that reads public package indexes; it never " <>
        "runs in a product, and the kernel depends on this package, not the reverse",
    "packages/lagrange_host/lib/lagrange_host/published.ex" =>
      "the host package's operator probe, a workstation library that host.deploy and " <>
        "host.sites call to request the operator's own published hosts; it never runs in " <>
        "a product, and Lagrange.Http lives in the kernel, which depends on this package",
    "packages/lagrange_site/lib/mix/tasks/lagrange_site.refresh_font_catalog.ex" =>
      "an operator's mix task that refreshes a checked-in catalog; it never " <>
        "runs in a product",
    "packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex" =>
      "writes routes to the edge proxy's admin API over a unix socket, which " <>
        "Finch dials and Lagrange.Http's options do not; it is this platform's " <>
        "own proxy, not an outside service",
    "packages/lagrange_hosting/lib/lagrange/hosting/probe.ex" =>
      "polls a generated app this platform is running on loopback; it is a " <>
        "readiness gate, not a reference fetch, and no designer names its address",
    "packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start/forward.ex" =>
      "forwards a held request to the sandbox this platform just woke, at the " <>
        "address the edge dials (`sandbox/FR-348`); the sender gets the " <>
        "application's own status, headers and body, which Lagrange.Http's " <>
        "2xx-only answer drops",
    "packages/lagrange_kernel/lib/lagrange/http.ex" =>
      "the service seam: one timeout, one body cap and one error shape for " <>
        "every port's Http adapter",
    "packages/lagrange_storage/lib/lagrange/storage/objects.ex" =>
      "speaks S3 through ReqS3's signing steps; the store is this " <>
        "platform's own bucket, not a service a person names",
    "packages/lagrange_site/lib/lagrange_site/fetch.ex" =>
      "the seam itself: it connects to the address `Address.resolve/2` " <>
        "returned, follows redirects by hand and caps the body",
    "packages/lagrange_model_access/lib/lagrange/model_access/api/provider/anthropic.ex" =>
      "streams the model's reply as server-sent events while it arrives, " <>
        "which Lagrange.Http's capped body cannot",
    "packages/lagrange_ai/lib/lagrange_ai/gateway.ex" =>
      "a tenant application's client of the platform's gateway; an " <>
        "installable package may not depend on Lagrange.Http (`platform/FR-011`)",
    "packages/payment_providers/lib/payment_providers/http.ex" =>
      "an open package's one seam to its payment providers, with its own " <>
        "body cap; it depends on no Lagrange package (`platform/FR-011`)"
  },
  "one_prose_payload" => [
    "packages/lagrange_engine/lib/lagrange/engine/roles/model/prose.ex"
  ],
  "pipeline_readers" => [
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
    "packages/lagrange_engine/lib/lagrange/engine/run_workspace.ex",
    "packages/lagrange_engine/lib/lagrange/engine/stage_tools.ex"
  ],
  "raw_ecto" => %{
    "packages/visitor_sign_in/lib/visitor_sign_in/store/ecto.ex" =>
      "an open package's store for an application's own Ecto repo; it depends on " <>
        "no Ash, and spending an entry is one conditional statement",
    "packages/lagrange_loop/lib/lagrange/loop/watch.ex" =>
      "`watching?/1` reads `pg_stat_activity` for the watch's `application_name` " <>
        "(`coding-loop/FR-461`); PostgreSQL owns that view and no Ash resource does",
    "packages/lagrange_loop/lib/lagrange/loop/drill.ex" =>
      "asks the drill repo `select current_database()` to prove it answers on the " <>
        "copy's database before any fault is injected; PostgreSQL owns that function " <>
        "and no Ash resource does",
    "packages/lagrange_engine/lib/mix/tasks/lagrange.engine.run.trace.ex" =>
      "a diagnostic that starts the repo alone, so no worker claims the parked " <>
        "run it prints; it reads `engine_runs` and `oban_jobs` rows as stored",
    "packages/lagrange_engine/lib/mix/tasks/lagrange.engine.run.timeline.ex" =>
      "a diagnostic that reads one run across `engine_runs`, `engine_stages`, " <>
        "`engine_gates` and `oban_jobs` in one ordered union, which no Ash read spans",
    "packages/lagrange_web_kit/lib/lagrange_web/plugs/health.ex" =>
      "`SELECT 1` asks whether the repo answers at all; no Ash resource is the subject",
    "packages/lagrange_kernel/lib/lagrange/platform_release_rehearsal_export.ex" =>
      "rewrites and scans every text column of every public table of a scratch restore " <>
        "(`platform/FR-229`); the tables are those the database holds, not one Ash resource's",
    "packages/lagrange_hosting/lib/lagrange/hosting/workers/await_capacity.ex" =>
      "finds and wakes its own queued `Oban.Job` rows (`Oban.retry_all_jobs/1` " <>
        "takes an Ecto query); no Ash resource owns `oban_jobs`",
    "packages/lagrange_hosting/lib/lagrange/hosting/workers/request_activity_scrape_worker.ex" =>
      "reads and writes `Oban.Job.meta`, the previous pass's state",
    "packages/lagrange_hosting/lib/lagrange/hosting/reencrypt_credentials.ex" =>
      "rewrites the raw ciphertext of every `AshSandbox.EncryptedSecret` column " <>
        "in one transaction per table; an Ash read decrypts under the current key " <>
        "only, and an update would run each resource's actions over a key rotation",
    "packages/lagrange_resource/lib/lagrange/resource/secrets/reencrypt.ex" =>
      "rewrites the raw ciphertext of every declared secret column in one " <>
        "transaction per table (`platform/FR-282`); an Ash read opens under the " <>
        "current key only, and an update would run each resource's actions over a key rotation",
    "packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex" =>
      "a counted DELETE of settled `OrphanedStore` rows; the resource " <>
        "deliberately declares no read that could own the filter (see its moduledoc)",
    "packages/lagrange_kernel/lib/lagrange/platform_migrations.ex" =>
      "reads the repo's migration config and inserts split parts' versions into " <>
        "`schema_migrations`, which `Ecto.Migrator` owns and no Ash resource does",
    "packages/lagrange_loop/lib/lagrange/loop/rehearsal/migrations.ex" =>
      "reads `schema_migrations`, which `Ecto.Migrator` owns and no Ash resource does, " <>
        "and runs the checkout's pending loop migrations in the rehearsal sandbox's " <>
        "transaction, where `Ecto.Migrator`'s own task would commit them on another connection",
    "packages/lagrange_kernel/lib/lagrange/metering/actions/run_spend.ex" =>
      "one aggregate over a run's consumption records and its stages' open " <>
        "reservations; no Ash aggregate spans the two domains",
    "packages/lagrange_kernel/lib/lagrange/metering/metering.ex" =>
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
    "packages/lagrange_kernel/lib/lagrange/tenancy/workers/backfill_content_key.ex" =>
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
    "packages/lagrange_kernel/lib/lagrange/tenancy/fair_engine.ex" =>
      "an `Oban.Engine` implementation; it is Oban's own job table",
    "packages/lagrange_engine/lib/lagrange/engine/workers/stage_worker.ex" =>
      "writes its wait counter into `Oban.Job.meta`",
    "packages/lagrange_kernel/lib/lagrange/tenancy/purge.ex" =>
      "counted batched DELETEs of a finalized organization's rows; each WHERE " <>
        "is compiled from an Ash filter via `Ash.Query.data_layer_query/1`, " <>
        "plus one migration ledger table no resource owns",
    "packages/lagrange_kernel/lib/lagrange/tenancy/changes/hold_provision_claim.ex" =>
      "clears a claim column after the transaction without running the " <>
        "tenant's update validations; a failure is logged and swallowed",
    "packages/lagrange_engine/lib/lagrange/engine/changes/name_a_settled_call.ex" =>
      "reads the `name` an earlier `:tool_call` row carried, matched on " <>
        "`payload->>'tool_use_id'`, from inside `RunEvent`'s own create change; " <>
        "the keys are jsonb, not attributes, so an Ash read would carry the same " <>
        "SQL as a fragment",
    "packages/lagrange_engine/lib/lagrange/engine/stage_runner.ex" =>
      "`Repo.transaction` around a lease release and its settle job's insert, " <>
        "so neither lands without the other",
    "packages/lagrange_kernel/lib/lagrange/advisory_lock.ex" =>
      "takes `pg_advisory_xact_lock` inside a transaction; the lock is a " <>
        "PostgreSQL primitive with no rows and no resource to own it",
    "packages/lagrange_engine/lib/lagrange/engine/workers/raw_capture_sweep_worker.ex" =>
      "a counted DELETE of old executor recordings with a correlated anti-join " <>
        "against `record` replay pairs; no Ash bulk destroy expresses the `exists`",
    "packages/lagrange_engine/lib/lagrange/engine/flow/resume.ex" =>
      "reads the executing flow-step `Oban.Job` rows a restart interrupted, by " <>
        "`attempted_at` and `args->>'flow'`; no Ash resource owns `oban_jobs`",
    "packages/lagrange_engine/lib/lagrange/engine/flow/stranded.ex" =>
      "reads the run ids of live flow-step `Oban.Job` rows by `args->>'run_id'`; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_observability/lib/lagrange/observability/partitions.ex" =>
      "creates, attaches and drops the day partitions of `observability_batches` " <>
        "and reads `pg_inherits`; DDL and the catalog have no Ash resource",
    "packages/lagrange_observability/lib/lagrange/observability/events.ex" =>
      "inserts a batch's events in one `unnest` statement with `ON CONFLICT DO NOTHING` " <>
        "and counts the rows written; an Ash bulk create reports no skipped duplicate",
    "packages/lagrange_kernel/lib/lagrange/outbox/changes/act_on_job.ex" =>
      "finds a receipt's latest `Oban.Job` by its args to retry or cancel it; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex" =>
      "reads `schema_migrations` before a command acts (`coding-loop/FR-512`), " <>
        "which `Ecto.Migrator` owns and no Ash resource does",
    "packages/lagrange_observability/lib/lagrange/observability/fold.ex" =>
      "marks a page of batches folded by id, inserts a late batch's marker with " <>
        "`ON CONFLICT DO NOTHING` on the partitioned table, whose upsert AshPostgres " <>
        "cannot express, and prunes hour rollups by one counted DELETE",
    "packages/lagrange_observability/lib/lagrange/observability/series.ex" =>
      "unnests a batch's payload records and steps rollups into time buckets " <>
        "with `floor(extract(epoch ...))` grouping; no Ash aggregate expresses either",
    "packages/lagrange_observability/lib/lagrange/observability/records.ex" =>
      "unnests the kept batches' payload records to filter event records by " <>
        "envelope kind and count records per name; no Ash query reads inside `jsonb_array_elements`",
    "packages/lagrange_observability/lib/lagrange/observability/rollup_reporter.ex" =>
      "one grouped count of funnel events per funnel, step and minute; no Ash " <>
        "aggregate groups by an expression",
    "packages/lagrange_observability/lib/lagrange/observability/queue_depth.ex" =>
      "one grouped count of waiting `Oban.Job` rows per queue and state for the " <>
        "queue-depth poller; no Ash resource owns `oban_jobs`",
    "packages/lagrange_kernel/lib/lagrange/tenancy/workers/resume_suspended_jobs.ex" =>
      "retries a tenant's `Oban.Job` rows a suspension cancelled, by `args->>'tenant_id'` " <>
        "and the last error, with `Oban.retry_all_jobs/2`; no Ash resource owns `oban_jobs`",
    "packages/lagrange_kernel/lib/lagrange/platform_application.ex" =>
      "counts `available` `Oban.Job` rows per queue outside the running set at boot; " <>
        "no Ash resource owns `oban_jobs`",
    "packages/lagrange_kernel/lib/lagrange/platform_job_keeper.ex" =>
      "renews `attempted_at` of the executing `Oban.Job` rows this node runs; " <>
        "no Ash resource owns `oban_jobs`"
  },
  "read_then_filter" => %{
    "packages/lagrange_loop/lib/lagrange/loop/stand/world.ex" =>
      "`Enum.uniq_by/2` counts one park per run, keyed by `task_run_id` or, for an " <>
        "event with no run, by its `seq`; no single column carries that key for `distinct`",
    "packages/lagrange_hosting/lib/lagrange/hosting/gateway_adoption.ex" =>
      "a sandbox's mechanism counts as the moved gateway's by what the configured " <>
        "registry resolves it to at run time; no column holds that",
    "packages/lagrange_loop/lib/lagrange/loop/invariants.ex" =>
      "a run's `repo_root` is a checkout path or a repository name; `Repository.name/1` " <>
        "reads the name of a path, which no column holds",
    "packages/lagrange_loop/lib/lagrange/loop/mcp.ex" =>
      "a presence row counts only while its server's process lives, " <>
        "checked with `Process.alive?/1` or `kill -0`; no column holds that",
    "packages/lagrange_hosting/lib/lagrange/hosting/published_hosts.ex" =>
      "the query keeps each environment's latest deployment with `distinct`; a state " <>
        "condition in the query would apply before `distinct` and keep the latest live " <>
        "one instead, so `Enum.filter/2` drops environments whose latest is not live",
    "packages/lagrange_hosting/lib/lagrange/hosting/reconcile.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:mark_failed` updates succeeded; nothing is filtered out",
    "packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "`:release` updates succeeded; nothing is filtered out",
    "packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex" =>
      "`Enum.count/2` over rows the query already chose, counting which " <>
        "stale starts `withdraw_start/2` withdrew; nothing is filtered out",
    "packages/lagrange_app/lib/lagrange_app/probe.ex" =>
      "the probe seeds a generated app's resource it knows only at run time; " <>
        "`Enum.filter/2` keeps the visitor's own row without assuming the " <>
        "resource's read action takes a filter",
    "packages/lagrange_engine/lib/lagrange/engine/evals/experiments/start.ex" =>
      "the read locks every experiment sharing a route, live or not, so two " <>
        "starts serialize; only then is the live one picked out",
    "packages/lagrange_engine/lib/lagrange/engine/stage_tools.ex" =>
      "`Enum.filter/2` keeps the run's stages before this one from the " <>
        "run's own stage list, which the code interface reads whole"
  },
  "req_through_http" => [
    "packages/lagrange_host/lib/mix/tasks/services.outdated.ex",
    "packages/lagrange_host/lib/lagrange_host/published.ex",
    "packages/lagrange_site/lib/mix/tasks/lagrange_site.refresh_font_catalog.ex",
    "packages/lagrange_hosting/lib/lagrange/hosting/probe.ex",
    "packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start/forward.ex",
    "packages/lagrange_kernel/lib/lagrange/http.ex",
    "packages/lagrange_site/lib/lagrange_site/fetch.ex",
    "packages/lagrange_storage/lib/lagrange/storage/objects.ex",
    "packages/lagrange_model_access/lib/lagrange/model_access/api/provider/anthropic.ex",
    "packages/lagrange_ai/lib/lagrange_ai/gateway.ex",
    "packages/payment_providers/lib/payment_providers/http.ex"
  ],
  "tenancy_names_no_participant" => %{
    "packages/lagrange_kernel/lib/lagrange/tenancy/tenant.ex" =>
      "the defaults of two compile reads, as atoms: an Ash relationship and a calculation take " <>
        "the module at compile time, and a product's config may name another"
  },
  "no_runtime_atoms" => %{
    "packages/lagrange_engine/lib/lagrange/engine/flow/dsl/transformers/process_defaults.ex" =>
      "a DSL transformer: names a flow's pipeline after its module, at compile time",
    "packages/lagrange_resource/lib/lagrange/resource/record_reference.ex" =>
      "a DSL transformer's helper: names a reference's kind attribute after its role, at compile time",
    "packages/lagrange_resource/lib/lagrange/resource/transformers/record_reference.ex" =>
      "a DSL transformer: names a reference's id attribute after its role, at compile time",
    "packages/lagrange_loop/lib/lagrange/loop/live_code.ex" =>
      "loads the modules of the build by name at run start; loading names each module anyway",
    "packages/lagrange_kernel/lib/lagrange/platform_migrations.ex" =>
      "names the move modules a release's own migration source lists, at setup",
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/config_prune.ex" =>
      "an upgrader: names modules the product's config spells, in a mix run",
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/defaults.ex" =>
      "an upgrader: names modules the packages' source declares, in a mix run",
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/test_helper.ex" =>
      "an upgrader: names modules the product's test helper spells, in a mix run",
    "packages/gatehouse/lib/gatehouse/compile_connected.ex" =>
      "a gate tool: names apps of the checked-out tree, in a mix run",
    "packages/gatehouse/lib/gatehouse/copies.ex" =>
      "a gate tool: names modules the scanned product and packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph.ex" =>
      "a gate tool: names modules the scanned source references, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/contexts.ex" =>
      "a gate tool: names modules the scanned source declares, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/surface.ex" =>
      "a gate tool: names modules the packages' api.snapshot lists, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/tree.ex" =>
      "a gate tool: names the context directories of the scanned tree, in a mix run",
    "packages/gatehouse/lib/gatehouse/graph/references.ex" =>
      "a gate tool: names modules the scanned source references, in a mix run",
    "packages/gatehouse/lib/gatehouse/mutation/scope.ex" =>
      "a gate tool: names functions an operator lists, in a mix run",
    "packages/gatehouse/lib/gatehouse/package_surface.ex" =>
      "a gate tool: names modules the scanned packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/package_surface/api.ex" =>
      "a gate tool: names modules the scanned packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/package_surface/api/dsl.ex" =>
      "a gate tool: names modules the scanned packages declare, in a mix run",
    "packages/gatehouse/lib/gatehouse/registries/source.ex" =>
      "a gate tool: names modules the scanned source references, in a mix run",
    "packages/gatehouse/lib/gatehouse/source_rules/new_exports.ex" =>
      "a gate tool: names modules the diff's source declares, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/affected.ex" =>
      "a gate tool: names test partitions of the tree, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/closure.ex" =>
      "a gate tool: names modules the scanned tests reference, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/reach.ex" =>
      "a gate tool: names modules the scanned source references, in a mix run",
    "packages/gatehouse/lib/gatehouse/tests/quarantine.ex" =>
      "a gate tool: names test kinds of the tree, in a mix run",
    "packages/gatehouse/lib/mix/tasks/gatehouse.run.ex" =>
      "a mix task: the gate name an operator types, once per run",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_refs.ex" =>
      "a gate tool: names modules the specs cite, in a mix run",
    "packages/lagrange_admin_kit/lib/lagrange_admin_web/pages.ex" =>
      "names the admin's compiled live resources, a closed set",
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
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.owner_list.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.page.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.relation.ex" =>
      "a generator: the names an operator types, in a mix run",
    "packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.install.ex" =>
      "an installer: names the config keys of the product's config files, in a mix run",
    "packages/lagrange_model_access/lib/lagrange/model_access/backend.ex" =>
      "names a backend per compiled provider, a closed set",
    "packages/lagrange_model_access/lib/lagrange/model_access/media.ex" =>
      "names a backend per compiled provider, a closed set",
    "packages/lagrange_payments/lib/mix/tasks/lagrange_payments.install.ex" =>
      "a generator: names the app's own modules, in a mix run",
    "packages/lagrange_kernel/lib/lagrange/accounts/organization_creation.ex" =>
      "names a refusal per tenant state, a closed enum",
    "packages/lagrange_kernel/lib/lagrange/passkeys/strategy/transformer.ex" =>
      "a Spark transformer: names an action per declared strategy, at compile time",
    "packages/lagrange_resource/lib/lagrange/resource/effects/check.ex" =>
      "a compile-time check: names modules the resource's source aliases"
  },
  "owner_lookup_confined" => %{
    "packages/lagrange_resource/lib/lagrange/owner.ex" => "the one owner lookup",
    "packages/gatehouse/lib/gatehouse/capped.ex" =>
      "a capped rule or step keeps its caller's `$callers` chain, as Task does, and reads no owner",
    "packages/gatehouse/lib/gatehouse/config.ex" =>
      "a scoped seam (`testing/FR-1333`) reads the value its setter's chain holds, not an owner; gatehouse does not depend on Lagrange.Owner",
    "packages/gatehouse/lib/gatehouse/source_rules/owner_lookup.ex" =>
      "the rule itself, which names the walk it looks for"
  },
  "telemetry_declared" => [
    Lagrange.Hosting.Telemetry,
    Lagrange.Hosting.Routing.Telemetry,
    Lagrange.Hosting.Routing.Verification,
    Lagrange.Accounts.Telemetry,
    Lagrange.Http,
    Lagrange.Tenancy.Telemetry,
    Lagrange.Engine.Telemetry,
    Lagrange.Metering.Workers.MeteringWriter,
    Lagrange.ModelAccess.Catalog,
    Lagrange.ModelAccess.Cli.Fallback,
    Lagrange.ModelAccess.Media,
    Lagrange.Resource.Secrets.Reveal,
    LagrangeWeb.Experiments,
    Lagrange.Observability.Health,
    Lagrange.Observability.Catalog,
    LagrangeWeb.Interaction.Telemetry,
    LagrangeWeb.Shell.Redraw
  ],
  "telemetry_derived" => [
    "packages/lagrange_observability/lib/lagrange/observability/queue_depth.ex",
    "packages/lagrange_observability/lib/lagrange/observability/step_cost.ex"
  ],
  "put_env" => %{
    "packages/lagrange_kernel/test/lagrange/platform_suite_connection_test.exs" =>
      "`Suite.prepare/2` reads and writes the application's own env, which an overlay cannot show it",
    "packages/lagrange_ai/test/test_helper.exs" =>
      "points the node-wide Req options at the fake before any test starts",
    "packages/lagrange_hosting/test/test_helper.exs" =>
      "points the sandbox database at the run's own server, known only once the kit started it",
    "packages/lagrange_test_kit/test/lagrange_test_kit/hold_global_config_test.exs" =>
      "proves `hold_global_config/0` undoes writes to the global env, so it has to write there"
  },
  "process_internals" => %{
    "packages/gatehouse_openspec/test/gatehouse/open_spec/spec_refs_ignored_tree_test.exs" =>
      "traces the node's file server to count the listings a check makes, which no event shows",
    "packages/gatehouse/test/gatehouse/graph/references_walk_test.exs" =>
      "counts the parses of a walk, a pure call that emits nothing",
    "packages/lagrange_hosting/test/lagrange/hosting/routing/reconcile_schedule_test.exs" =>
      "reads the interval the reconciler schedules on, which it emits nowhere",
    "packages/gatehouse/test/gatehouse/raw_file_test.exs" =>
      "traces the node's file server to show a read sends it nothing, which no event can show",
    "packages/lagrange_kernel/test/lagrange/product/wiring_test.exs" =>
      "traces the node's file server for the mix files a transform reads, which it emits nowhere",
    "packages/lagrange_loop/test/lagrange/loop/watch_read_parse_once_test.exs" =>
      "traces the YAML parses of one read, a pure call that emits nothing"
  },
  "no_root_walk" => %{
    "packages/gatehouse/lib/gatehouse/brief/files.ex" =>
      "walks a context's own lib and test directories",
    "packages/gatehouse/lib/gatehouse/graph/tree.ex" =>
      "walks the graph's configured lib tree and its callers' directories",
    "packages/gatehouse/lib/gatehouse/seat/prune.ex" =>
      "lists the aborted-fetch files under a clone's `.git/objects`, which git never lists (`testing/FR-2074`)",
    "packages/gatehouse/lib/gatehouse/stale_dependents.ex" =>
      "lists the build directories under `_build`, which git ignores and so never lists",
    "packages/gatehouse/lib/gatehouse/tests/closure.ex" =>
      "walks a fixture root that is no git checkout, where nothing lists it",
    "packages/gatehouse/lib/gatehouse/worktree_removal.ex" =>
      "walks a worktree directory that is no git checkout of the repository it is removed from",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex" =>
      "walks the specs directory of one change",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/deps_cache.ex" =>
      "links one dependency's directory from the build cache, which git never lists",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install.ex" =>
      "walks the plugin's shipped skills directory, outside any checkout",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/skills_install/store.ex" =>
      "prunes a skills store directory in the home directory, outside any checkout",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_bytes.ex" =>
      "walks the specs directory of one change",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/spec_refs.ex" =>
      "walks the specs directory of one change",
    "packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_binaries.ex" =>
      "walks one archived change's directory"
  },
  "link" => %{
    "packages/lagrange_hosting/test/lagrange/hosting/gateway_fresh_host_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`sandbox/FR-1564`)",
    "ops/test/platform/platform_laws_new_domain_test.exs" =>
      "links the other packages and the lock into a copy tree under its tmp_dir, and a copied build's `priv` to the sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1636`)",
    "ops/test/platform/platform_laws_billing_test.exs" =>
      "links the other packages and the lock into a copy tree under its tmp_dir, and a copied build's `priv` to the sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1636`)",
    "packages/lagrange_host/test/toolchain_locale_test.exs" =>
      "links a locale path to a sibling file in its own tmp dir, never an ancestor (`deployment/FR-485`)",
    "ops/test/gates/old_names_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/gatehouse/test/gatehouse/maintain_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/gatehouse/test/gatehouse/source_rules_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/gatehouse/test/gatehouse/tests/lanes_test.exs" =>
      "links a fixture root under the system temp directory back to itself for the run hygiene check to find (`testing/FR-905`)",
    "packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs" =>
      "links a build's dependency directory to a sibling `deps/`, as Mix does, never an ancestor",
    "packages/lagrange_loop/test/lagrange/loop/slot_test.exs" =>
      "links a slot build's dependency `priv` and `src` to the slot's sibling `deps/`, as Mix does, never an ancestor (`coding-loop/FR-447`)",
    "packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs" =>
      "links a build's dependency directory to a sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1175`)",
    "packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs" =>
      "links a worktree's `deps` and `_build` to a sibling shared directory or one that does not exist, never an ancestor (`testing/FR-1003`, `testing/FR-1307`)",
    "packages/gatehouse_openspec/test/lane_new_test.exs" =>
      "links a checkout's `deps` to a sibling shared directory, never an ancestor (`testing/FR-1109`)",
    "ops/test/gates_worktree_check_test.exs" =>
      "links a build's dependency `priv` to a sibling `deps/`, as Mix does, never an ancestor (`gates/FR-026`)",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_node_modules_test.exs" =>
      "links a `node_modules/.bin` entry to a sibling package file, as npm does, never an ancestor (`testing/FR-2068`)",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_ready_test.exs" =>
      "links a stub `mix` to the file `lagrange-mix` beside it, as a shim host does, never an ancestor (`coding-loop/FR-2128`)",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_warm_test.exs" =>
      "links a build's dependency `priv` to a sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1339`)",
    "ops/test/starter_warm_check_test.exs" =>
      "links a build's dependency `priv` to a sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1327`)",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/warm_worktree_test.exs" =>
      "links a build's dependency `priv` to a sibling `deps/`, as Mix does, never an ancestor (`testing/FR-1327`)",
    "packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_linked_deps_test.exs" =>
      "links a product worktree's `deps` and `_build` to its sibling main checkout's, never an ancestor (`platform/FR-272`)",
    "ops/test/seed_builds_test.exs" =>
      "links a worktree's `deps` to its sibling main checkout's, never an ancestor (`testing/FR-1045`)",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/schemas_test.exs" =>
      "tests the schema link, whose target is the package's schemas, never an ancestor",
    "packages/lagrange_host/test/slot_rpc_test.exs" =>
      "links a deployed slot to the release `host-health.sh` asks",
    "packages/lagrange_host/test/deploy_steps_test.exs" =>
      "links a host's previous release to a sibling release, as the host's does, never an ancestor",
    "packages/lagrange_host/test/deploy_without_root_test.exs" =>
      "links a host's previous and current releases to sibling releases, as the host's do, never an ancestor",
    "packages/lagrange_host/test/host_escrow_init_test.exs" =>
      "links a sibling repository to prove a key directory reached through it still counts as inside, never an ancestor",
    "packages/lagrange_host/test/gateway_status_test.exs" =>
      "links a host's current release to a sibling release and the gateway's `current` to a release name, never an ancestor",
    "packages/lagrange_host/test/host_health_script_test.exs" =>
      "links a host's current release and slots to sibling releases, never an ancestor",
    "packages/lagrange_host/test/lagrange_status_test.exs" =>
      "links release names that resolve to nothing, as a host's deployed slots do",
    "packages/lagrange_host/test/old_names_test.exs" =>
      "links a host's current release to a sibling slot, never an ancestor",
    "packages/lagrange_host/test/release_backup_test.exs" =>
      "links a host's current release to a sibling slot, never an ancestor",
    "packages/lagrange_host/test/release_probe_test.exs" =>
      "links release names that resolve to nothing, as a host's deployed slots do",
    "packages/lagrange_host/test/serving_link_test.exs" =>
      "links a host's serving path through its deployed directory to a sibling release, never an ancestor",
    "packages/lagrange_host/test/sandbox_launch_test.exs" =>
      "links release names that resolve to nothing, as a host's deployed slots do",
    "packages/lagrange_host/test/toolchain_backends_test.exs" =>
      "links a link directory's name to an install's script, as an earlier converge left it, never a directory",
    "packages/lagrange_hosting/test/lagrange/hosting/gateway_upgrade_test.exs" =>
      "links a gateway root's `current` to a sibling gateway, as the host's does; the switch repoints it",
    "packages/lagrange_hosting/test/lagrange/hosting/host_gateway_test.exs" =>
      "links a gateway root's `current` to a sibling gateway, as the host's does; the script repoints it",
    "packages/lagrange_kernel/test/lagrange/product/wiring_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/lagrange_model_access/test/lagrange/model_access/delegated_launch_test.exs" =>
      "links a tools directory through siblings it removes on exit, never an ancestor",
    "packages/lagrange_model_access/test/lagrange/model_access/delegated_tenant_home_test.exs" =>
      "links a storage root from a sibling it removes on exit, never an ancestor",
    "packages/lagrange_model_access/test/lagrange/model_access/toolchain_real_path_test.exs" =>
      "links a toolchain directory to a sibling, never an ancestor",
    "packages/lagrange_storage/test/lagrange/storage/confinement_test.exs" =>
      "links out of a storage root to test confinement; no link targets an ancestor",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs" =>
      "links a build's `priv` to a missing sibling path inside its own tmp dir, never an ancestor (`coding-loop/FR-833`)",
    "packages/lagrange_host/test/host_converge_loop_probe_test.exs" =>
      "links a timer unit to a sibling unit file in its own tmp dir, never an ancestor",
    "packages/lagrange_host/test/loop_host_health_test.exs" =>
      "links a fake `/proc` entry's `cwd` to a sibling directory in its own tmp dir, never an ancestor",
    "packages/lagrange_host/test/loop_host_lane_gate_disk_io_test.exs" =>
      "links a seat's `_build` to a sibling directory in its own tmp dir, never an ancestor; the script under test removes it",
    "packages/lagrange_host/test/loop_host_lane_gate_stray_test.exs" =>
      "links a fake `/proc` entry's `cwd` to a sibling directory in its own tmp dir, never an ancestor",
    "packages/lagrange_host/test/toolchain_account_hex_test.exs" =>
      "links a toolchain version to a sibling install in its own tmp dir, never an ancestor",
    "packages/lagrange_loop/test/lagrange/loop/warm_package_seed_test.exs" =>
      "links a built dependency's `priv` to a sibling deps directory in its own tmp dir, never an ancestor",
    "packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs" =>
      "links a slot's built library `src` to a sibling source directory in its own tmp dir, never an ancestor",
    "packages/lagrange_loop/test/lagrange/loop/worktree_sweep_test.exs" =>
      "links a worktree's `deps` to a sibling directory in its own tmp dir, never an ancestor"
  },
  "git_init_branch" => %{
    "packages/lagrange_gen/test/lagrange_gen/test_hygiene_git_init_test.exs" =>
      "holds the forms the row refuses as source text for `testing/FR-1442/S1`"
  },
  "git_init_bare_pathless" => %{
    "packages/lagrange_gen/test/lagrange_gen/test_hygiene_bare_init_test.exs" =>
      "holds the forms the row refuses as source text for `testing/FR-9161/S1`",
    "packages/lagrange_gen/test/lagrange_gen/test_hygiene_git_init_test.exs" =>
      "holds a branchless bare init as source text for the sibling row's `testing/FR-1442/S1`",
    "packages/gatehouse/test/gatehouse/tests/hermetic_git_test.exs" =>
      "runs the path-less bare init in a child under a caller's GIT_DIR, the oracle of `testing/FR-9160/S1`",
    "packages/lagrange_host/test/loop_host_bare_checkout_test.exs" =>
      "reproduces the flip of a loop checkout with a path-less bare init under its GIT_DIR (`deployment/FR-2625`)"
  },
  "tmp_dir" => %{
    "packages/lagrange_hosting/test/lagrange/hosting/gateway_fresh_host_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`sandbox/FR-1564`)",
    "packages/lagrange_hosting/test/lagrange/hosting/beam/workspace_service_test.exs" =>
      "its unix socket sits under the system temp directory, as a test's own directory exceeds the socket path limit, and is removed on exit",
    "packages/lagrange_storage/test/lagrange/storage/backend_parity_test.exs" =>
      "its unix socket sits under the system temp directory, as a test's own directory exceeds the socket path limit, and is removed on exit",
    "packages/gatehouse/test/gatehouse/runners_test.exs" =>
      "runs the shipped format command in a project of its own, outside this repository's `.formatter.exs`",
    "packages/gatehouse/test/mix/tasks/gatehouse_install_phoenix_settings_test.exs" =>
      "`phx.new` makes a project that must sit outside this umbrella",
    "packages/gatehouse_openspec/test/claude_plugin_test.exs" =>
      "the hooks walk up to the nearest `.gatehouse.exs` and `mix.exs`, so the project sits outside this repository",
    "packages/gatehouse_openspec/test/claude_plugin_commit_dir_test.exs" =>
      "the commit hook walks up to the nearest `.gatehouse.exs`, so an ungated fixture checkout sits outside this repository (`verification/FR-1050`)",
    "packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_install_test.exs" =>
      "runs `git init` for a tree that must sit outside this repository",
    "ops/test/gates/old_names_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "ops/test/seed_builds_test.exs" =>
      "builds a main checkout and its linked worktree outside the repo, where git sees no enclosing checkout (`testing/FR-909`)",
    "packages/gatehouse/test/gatehouse/maintain_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/gatehouse/test/gatehouse/source_rules_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "packages/lagrange_kernel/test/lagrange/product/wiring_test.exs" =>
      "builds its linked tree under the system temp directory and removes it on exit (`testing/FR-907`)",
    "ops/test/support/orchestrator_live.ex" =>
      "each `claude -p` session runs in a scratch product outside this repository, so it loads no CLAUDE.md of this checkout (`coding-loop/FR-122`)",
    "ops/test/orchestrator_skill_live_test.exs" =>
      "each `claude -p` session runs in a scratch product outside this repository, so it loads no CLAUDE.md of this checkout (`coding-loop/FR-122`)",
    "packages/lagrange_host/test/loop_host_disk_keeper_test.exs" =>
      "a unix socket path must stay short, so its run directory sits under the system temp directory and `on_exit` removes it"
  },
  "internet_host" => %{
    "packages/lagrange_hosting/test/support/gateway_wire_peer.ex" =>
      "fetches each ex_sandbox ref the gateway_wire baseline names, the `gateway_wire` tier's one need; plain runs never build it"
  },
  "sleep" => %{
    "packages/lagrange_gen/test/lagrange_gen/generated_app_gates_test.exs" =>
      "the generated-app gate graders write a sleeping test for the hygiene check to find",
    "packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs" =>
      "waits for the verdict a detached hook process appends to a file; no BEAM event exists (`testing/FR-1033`)",
    "packages/gatehouse/test/gatehouse/githooks_commit_gate_killed_test.exs" =>
      "waits for the pid file the gate VM the hook started writes; an OS process emits no BEAM event",
    "packages/gatehouse/test/gatehouse/heavy_aging_test.exs" =>
      "waits for the runner, an OS process, to mark its ticket file kept back by the load",
    "packages/gatehouse/test/gatehouse/heavy_away_test.exs" =>
      "a queued run holds the seat a set time, so the holder's return must wait for its release (`testing/FR-1448`)",
    "packages/gatehouse/test/gatehouse/heavy_one_order_test.exs" =>
      "its fixture gate VMs retry their seat at a set interval, and it waits for a gate run's waiter file; an OS process emits no BEAM event",
    "packages/gatehouse/test/support/commit_gate_fixture.exs" =>
      "the stub gate VM it writes sleeps until the hook kills it",
    "packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_seed_test.exs" =>
      "its stub mix run takes a set time, so two land runs overlap",
    "packages/lagrange_host/test/loop_host_lane_gate_commit_test.exs" =>
      "pushes after `lagrange-lane-gate`, a shell script, began waiting for the mirror; an OS process emits no BEAM event (`deployment/FR-1627`)",
    "packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs" =>
      "drives `lagrange-lane-gate`, a shell script whose queued runs are OS processes; it waits on their files and holds fixed windows, and an OS process emits no BEAM event",
    "packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs" =>
      "drives `lagrange-lane-gate`, a shell script whose queued runs are OS processes; it waits on their files and holds fixed windows, and an OS process emits no BEAM event",
    "packages/lagrange_host/test/loop_host_lane_gate_test.exs" =>
      "drives `lagrange-lane-gate`, a shell script whose queued runs are OS processes; it waits on their files and holds fixed windows, and an OS process emits no BEAM event",
    "packages/lagrange_loop/test/lagrange/loop/rehearsal_lease_test.exs" =>
      "lets the keeper's renew timer fire inside the sandbox transaction, where a renewal emits nothing (`coding-loop/FR-378`)"
  },
  "support_require" => %{
    "packages/lagrange_hosting/test/lagrange/hosting/name_migrations_test.exs" =>
      "loads the migration templates a product copies, which nothing compiles",
    "packages/lagrange_kernel/test/lagrange/outbox/worker_name_migrations_test.exs" =>
      "loads the migration templates a product copies, which nothing compiles",
    "packages/lagrange_browser/test/test_helper.exs" =>
      "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_canvas/test/test_helper.exs" =>
      "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_site/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_web_kit/test/test_helper.exs" =>
      "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_ai/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_app/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/live_optimistic/test/test_helper.exs" =>
      "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_gen/test/test_helper.exs" => "loads the mutant `GATEHOUSE_MUTANT` names",
    "packages/lagrange_payments/test/test_helper.exs" =>
      "loads the mutant `GATEHOUSE_MUTANT` names"
  },
  "polls" => %{
    "packages/lagrange_hosting/test/lagrange/hosting/completion_build_wait_test.exs" =>
      "times how long the probe keeps asking a server that reports it is building",
    "packages/lagrange_host/test/slot_rpc_test.exs" =>
      "times the peer wait a slot node takes at boot and `rpc` beside it must not",
    "packages/lagrange_engine/test/promoted/let_the_kit_drive_stages/kit_settles_stages_test.exs" =>
      "the stage-cap graders time how long the kit's settle waits",
    "packages/lagrange_model_access/test/support/eventually.ex" =>
      "the package's wait primitive, which the subprocess tests use where no event is emitted",
    "packages/lagrange_model_access/test/lagrange/model_access/delegated_cancellation_test.exs" =>
      "waits for OS processes the wrapper signalled to leave the process table; " <>
        "an OS process's death emits no BEAM event",
    "packages/lagrange_model_access/test/lagrange/model_access/delegated_confinement_test.exs" =>
      "waits for a confined child, its confiner and its loopback bridge to leave " <>
        "the process table; an OS process's death emits no BEAM event",
    "packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs" =>
      "waits for the verdict a detached hook process appends to a file; no BEAM event exists (`testing/FR-1033`)",
    "packages/gatehouse/test/gatehouse/heavy_one_order_test.exs" =>
      "waits for a gate run's waiter file, written by an OS process that emits no BEAM event",
    "packages/gatehouse/test/mix/tasks/gatehouse_heavy_running_line_test.exs" =>
      "refutes a line on the output of `mix gatehouse.heavy`, an OS process, for a set window",
    "packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs" =>
      "times `gatehouse.quiet wait`, which must hold until the shell run it follows ends",
    "packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs" =>
      "drives `lagrange-lane-gate`, a shell script whose queued runs are OS processes; it waits on their files and holds fixed windows, and an OS process emits no BEAM event",
    "packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs" =>
      "drives `lagrange-lane-gate`, a shell script whose queued runs are OS processes; it waits on their files and holds fixed windows, and an OS process emits no BEAM event"
  },
  "wall_clock" => %{
    "packages/lagrange_engine/lib/lagrange/engine/clock.ex" =>
      "the engine clock is the one reader of the wall clock"
  }
}
