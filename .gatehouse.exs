[
  gates: Ops.Gates,
  planner: Ops.DiffScope,
  table: "docs/agents/gates.md",
  codemap: [doc: "docs/agents/codemap.md", packages: "packages/*", layers: "ops/layers.exs"],
  # `mix gatehouse.brief <Context>` and `--change <id>` (`testing/FR-1036`):
  # the packages whose contexts sit under `lib/lagrange`, declared with their
  # layers in `ops/contexts.exs`.
  brief: [
    namespace: Lagrange,
    contexts: "ops/contexts.exs",
    trees: [
      {"packages/lagrange_billing", "packages/lagrange_billing/lib/lagrange"},
      {"packages/lagrange_engine", "packages/lagrange_engine/lib/lagrange"},
      {"packages/lagrange_hosting", "packages/lagrange_hosting/lib/lagrange"},
      {"packages/lagrange_kernel", "packages/lagrange_kernel/lib/lagrange"},
      {"packages/lagrange_loop", "packages/lagrange_loop/lib/lagrange"},
      {"packages/lagrange_model_access", "packages/lagrange_model_access/lib/lagrange"},
      {"packages/lagrange_observability", "packages/lagrange_observability/lib/lagrange"},
      {"packages/lagrange_resource", "packages/lagrange_resource/lib/lagrange"},
      {"packages/lagrange_storage", "packages/lagrange_storage/lib/lagrange"}
    ],
    tests: "test/lagrange"
  ],
  docs: [
    paths: ["CLAUDE.md", "docs/agents/*.md"],
    bytes: "docs/agents/bytes.ceiling",
    # Loaded by every session: over its row fails the diff that touched it
    # (verification/FR-1094, owner decisions 2 and 3).
    hot: ["CLAUDE.md", "AGENTS.md"],
    unenforced: "docs/agents/unenforced-rules.ceiling",
    links: [
      "CLAUDE.md",
      "AGENTS.md",
      "docs/agents/**/*.md",
      "docs/measurements/**/*.md",
      "packages/*/usage-rules.md",
      "packages/*/priv/claude_plugin/skills/**/*.md"
    ]
  ],
  tests: [
    sources: [
      "packages/*/{lib,test_kit,dev,test}/**/*.ex",
      "packages/*/test/support/**/*.exs",
      "ops/lib/**/*.ex",
      "ops/test/support/**/*.ex"
    ],
    tests: ["packages/*/test/**/*_test.exs", "ops/test/**/*_test.exs"],
    exclude: ["**/promoted/**/support/**"],
    globals: [
      "mix.lock",
      "config/**",
      "packages/*/priv/repo/migrations/**",
      "packages/*/priv/repo/splits.exs",
      "ops/test/test_helper.exs",
      "ops/lib/lanes.ex",
      "packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex",
      "ops/tiers.exs"
    ],
    app_depth: 2,
    serial_tags: [:machine_global],
    # Functions a `setup` that ignores its context may not call: build them
    # once with `LagrangeTestKit.Fixtures.once/2` in `setup_all`
    # (`setup_rebuilds`, testing/FR-1100). Task 3.3.1 of
    # make-tests-fast-by-construction seeds it from 1.1, as `{Module, :function}`.
    fixture_builders: [],
    shared_tags: [:integration_docker, :a11y, :playwright],
    store: "lagrange-test-passes",
    lanes: Ops.Lanes,
    rule_tests: "ops/baselines/rule_tests.tsv",
    # `use Boundary` only annotates its module, so it does not make the node
    # reach take every function of it (SCR-005 of
    # select-tests-by-the-functions-they-reach; held by testing/FR-1296/S14).
    inert_uses: ["Boundary"]
  ],
  bookkeeping: [
    kinds: [
      register: ["ops/baselines/pipeline_stages.tsv", "**/derived.lock"],
      lock: ["openspec/specs/obligations.lock", "**/access.matrix"],
      bytes: ["**/bytes.ceiling", "**/options.ceiling"],
      keyed: [
        "**/test.ceiling",
        "**/time.ceiling",
        "**/complexity.ceiling",
        "**/hand_lines.ceiling",
        "**/unchecked_rules.ceiling",
        "ops/baselines/unauthorized_calls.ceiling"
      ],
      package_surface: ["packages/*/surface.baseline"],
      scalar: ["**/*.ceiling"],
      baseline: ["ops/baselines/*.tsv"]
    ],
    # Owner and kind of each ratchet file (testing/FR-929, testing/FR-930),
    # first match wins. A `debt: true` file's rows each end in
    # `# owner: <handle or change> until: <date>`.
    ratchets: [
      # Replaced by declare-the-public-surface-in-one-place; not paid down here.
      {["ops/baselines/boundary_opt_outs.tsv"],
       owner: "declare-the-public-surface-in-one-place", debt: true},
      {["packages/*/surface.baseline", "ops/baselines/boundary_exemptions.tsv"],
       owner: "declare-the-public-surface-in-one-place", ratchet: :down},
      {["ops/baselines/compile_connected.tsv", "ops/baselines/unlinked_scenarios.baseline"],
       owner: "@maxsvargal", debt: true},
      # Budgets carry a band and fall only past two (verification/FR-1090):
      # bytes max(10%, 512), counts max(10%, 1). Violation counts and the
      # inventories stay pinned.
      {["docs/agents/bytes.ceiling", "ops/baselines/memory.tsv"],
       owner: "@maxsvargal", band: {10, 512}},
      {["packages/*/options.ceiling", "ops/baselines/role_options.ceiling"],
       owner: "@maxsvargal", band: {10, 1}},
      {["**/*.ceiling", "ops/baselines/*", "openspec/specs/obligations.lock", "**/access.matrix"],
       owner: "@maxsvargal", ratchet: :down},
      {["**/derived.lock"],
       owner: "derive-a-products-tests-from-its-declarations", ratchet: :down}
    ],
    hints: %{
      "openspec/specs/obligations.lock" => "mix gatehouse.openspec.lock --write",
      "ops/baselines/compile_connected.tsv" =>
        "mix gatehouse.compile_connected --write --allow-raise",
      "ops/baselines/memory.tsv" => "mix gatehouse.memory --write"
    }
  ],
  compile_connected: [baseline: "ops/baselines/compile_connected.tsv"],
  memory: [baseline: "ops/baselines/memory.tsv"],
  # A step declares what it reads, or is in this shrinking baseline (gates/FR-032).
  step_inputs: [baseline: "ops/baselines/step_inputs.tsv"],
  boundary: [
    baseline: "ops/baselines/boundary_opt_outs.tsv",
    apps: "packages/*",
    uses: ["Boundary", "Lagrange.Domain"],
    exemptions: "ops/baselines/boundary_exemptions.tsv",
    roots: "packages/*"
  ],
  package_surface: [
    packages: "packages/*",
    consumers: ["packages/*", "ops"],
    # Each product of ops/canary.exs read at this commit (testing/FR-1022);
    # `mix gatehouse.surface --bump <product>` moves one to its main head.
    products: [
      axonn: "ea417e561a545cee9f6ab0ecef09c6ddce23a998",
      reelsberry: "96387c49ffa9619492e1cc0756bcf88859da1ff8"
    ],
    product_lock: :lagrange,
    callbacks: [AshAuthentication.Secret],
    os_env_exempt: [
      "packages/gatehouse/lib/**/*.ex",
      "packages/lagrange_test_kit/lib/**/*.ex",
      "packages/*/test_kit/**/*.ex",
      "packages/*/lib/mix/**/*.ex",
      "packages/lagrange_ai/lib/**/*.ex",
      "packages/lagrange_app/lib/lagrange_app/env.ex",
      "packages/lagrange_resource/lib/lagrange/env.ex",
      "packages/lagrange_engine/lib/lagrange/engine/executor/recording/secrets.ex",
      "packages/lagrange_hosting/lib/lagrange/hosting/sandbox_settings.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/cli/env.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/cli/stream.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/credentials/env.ex",
      "packages/lagrange_kernel/lib/lagrange/platform_release_database.ex",
      "packages/lagrange_storage/lib/lagrange/storage/repository/availability.ex"
    ]
  ],
  registries: [
    baseline: "ops/baselines/registries.baseline",
    queues: [kernel: ["packages/lagrange_kernel"]],
    config: [
      readers: [
        Application,
        {Lagrange.Config,
         [
           :get_env,
           :fetch_env,
           :fetch_env!,
           :compile_env,
           :compile_env!,
           :get_all_env,
           :moved_env,
           :seam!
         ]},
        LagrangeApp.Config,
        {LagrangePayments.Config, :lagrange_payments},
        {Lagrange.ModelAccess.Config, :lagrange_model_access, [:of]}
      ],
      external: [:ash_domains]
    ]
  ],
  mutation: [recorder: Gatehouse.OpenSpec.MutationRecorder],
  review: [
    sources: [
      Gatehouse.Review.Blast,
      Gatehouse.Review.Affected,
      Gatehouse.Review.Mutants,
      Gatehouse.OpenSpec.ReviewScope
    ]
  ],
  loop: [
    session_tokens: 400_000,
    # Temporary (2026-12-02): the gates and loop streams parked 0.5 and 0.7 of their last tasks on harness faults
    # (12 hung runs, broken slots), not on their agents, and the 0.3 default held the very change that fixes this.
    # Back to the default when hold-a-stream-only-for-the-parks-its-agents-caused lands.
    park_ceiling: 0.8,
    standing: [overflow: :split, base_moved: :merge, reserve: [:critical], split_depth: 2],
    finish: [critical: ["mix gatehouse.mutate"], merged: ["mix lagrange.loop rehearse --stale"]],
    read_only: ["openspec_check"],
    after_landing: [["mix", "gatehouse.seat.install"]],
    staging: [
      host: "dev-server",
      release: [
        row: "lagrange-console",
        dir: "apps/lagrange_console/_build/prod/rel/lagrange_console",
        build: [
          "sh",
          "-c",
          "cd apps/lagrange_console && MIX_DEPS_PATH=\"$PWD/../../deps\" mix release --overwrite && git rev-parse HEAD > _build/prod/rel/lagrange_console/REVISION"
        ],
        env: [{"MIX_ENV", "prod"}]
      ]
    ]
  ],
  shell: [
    operator: ["ops/scripts/**/*.sh", "packages/lagrange_host/priv/**/*.sh"],
    scripts: [],
    accounts: [
      "packages/lagrange_host/priv/bin/**/*.sh",
      "packages/lagrange_host/priv/ansible/roles/*/tasks/**/*.yml"
    ],
    account_names: ["axonn", "axonn-ci", "axonn-deploy", "axonn-gw"]
  ],
  ash_codegen: [
    projects: [
      {"packages/lagrange_kernel", :lagrange_kernel},
      {"packages/lagrange_billing", :lagrange_billing},
      {"packages/lagrange_storage", :lagrange_storage},
      {"packages/lagrange_model_access", :lagrange_model_access},
      {"packages/lagrange_engine", :lagrange_engine},
      {"packages/lagrange_observability", :lagrange_observability}
    ]
  ],
  sobelow: [projects: "packages/*"],
  prompt_names: [
    allow: [
      {"host.person",
       "the approved change add-a-person-to-the-host adds it; the loop_host accounts check names it (accepted by the person, standing permission 13)"}
    ]
  ],
  # verification/FR-1253: rule lines per file that name neither a check nor a reason.
  rule_checks: [
    paths: [
      "packages/*/usage-rules.md",
      "packages/*/usage-rules/**/*.md",
      "packages/*/priv/claude_plugin/skills/**/*.md"
    ],
    ceiling: "ops/baselines/unchecked_rules.ceiling"
  ],
  # verification/FR-1251: each package's doctests, read from its compiled modules.
  doctests: [projects: ["packages/*"]],
  # verification/FR-1249: each package's public Spark extensions, read from its compiled modules.
  dsl_examples: [projects: ["packages/*"]],
  # verification/FR-1250: the usage rules' part written from those extensions.
  dsl_rules: [projects: ["packages/*"]],
  heavy_run: [docker_free_floor: 3_000_000_000],
  # The Mac's DHCP host name reads as "192"; name its seat (testing/FR-1348).
  heavy: [seat: if(match?({:unix, :darwin}, :os.type()), do: "mac")],
  # The hand-back's heavy tiers run on the loop host (testing/FR-1211);
  # delete this to run the whole prepush gate on this machine again.
  handback: [host: "check", path: "/home/loop/prepush/lagrange", remote: "server"],
  # The commit gate and `lagrange-ci` run on the check host first and fall
  # back here when it is unreachable or busy past the bound (testing/FR-1456,
  # testing/FR-1457); GATEHOUSE_LOCAL_ONLY=1 keeps a run here.
  ci: [first: true, seats: [check: [host: "check"]]],
  # The next train (coding-loop/FR-849): forms once the newest entry settled or the oldest waited, at most 3 lanes.
  # The lander proves a queued lane on the check host's seats (coding-loop/FR-682).
  land: [proof: :remote, settle_s: 300, max_wait_s: 1200, max_lanes: 3],
  text: [
    cyrillic: :forbid,
    allow: [
      {"packages/*/priv/gettext/ru/LC_MESSAGES/*.po",
       "Russian translations; move out by ship-russian-translations-as-a-locale-package"},
      {"apps/lagrange_console/priv/gettext/ru/LC_MESSAGES/*.po",
       "the console's Russian version, ordered by the owner on 2026-11-24 (show-the-console-in-english-or-russian)"},
      {"packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md",
       "Russian example phrases; move into translation data by ship-russian-translations-as-a-locale-package"},
      {"openspec/specs/{agents,assets}/spec.md",
       "read-only to agents; a person translates them by keep-repository-text-in-english task 4.1"},
      {"openspec/changes/archive/2026-10-29-declare-deliverables-with-spark/specs/agents/spec.md",
       "the archived record of openspec/specs/agents/spec.md; translated with it by keep-repository-text-in-english task 4.1"}
    ]
  ],
  source_rules: [
    modules: [
      Ops.Gates.SourceRules.Core,
      Gatehouse.SourceRules.AshWay,
      Gatehouse.SourceRules.Telemetry,
      Gatehouse.SourceRules.OwnerLookup,
      Gatehouse.SourceRules.OutsideCalls,
      Gatehouse.SourceRules.StageKills,
      Gatehouse.SourceRules.TestHygiene,
      Gatehouse.SourceRules.TestIntegrity,
      Gatehouse.SourceRules.Shell,
      Gatehouse.SourceRules.ClaimFetch,
      Gatehouse.SourceRules.NewExports,
      Ops.Gates.SourceRules.CommentBudget,
      Gatehouse.SourceRules.Templates,
      Gatehouse.SourceRules.TestCodeInLib,
      Ops.Gates.SourceRules.HostPackage,
      Ops.Gates.SourceRules.WebKitDrawsNothing,
      Ops.Gates.SourceRules.IdentityOptions,
      Ops.Gates.SourceRules.OldNames,
      Ops.Gates.SourceRules.UnauthorizedCalls,
      Ops.Gates.SourceRules.UsageRules,
      Ops.Gates.SourceRules.AsyncCommit,
      Ops.Gates.SourceRules.ChildRunEnv,
      Ops.Gates.SourceRules.DockerVolumes,
      Ops.Gates.SourceRules.BulkErrors,
      Ops.Gates.SourceRules.AlertResolution,
      Ops.Gates.SourceRules.UnlistedSandbox,
      Ops.Gates.SourceRules.ServicePins,
      Ops.Gates.SourceRules.PlatformLaws,
      LagrangeTestKit.SourceRules.WorkspaceIo,
      Gatehouse.SourceRules.Declared
    ],
    exclude: [
      ~r{(^|/)packages/[^/]+/test_kit/|(^|/)packages/lagrange_test_kit_web/lib/|(^|/)packages/lagrange_test_kit/lib/}
    ],
    lib: "packages/*/lib/**/*.ex",
    tests: ["packages/*/test/**/*.{ex,exs}", "ops/test/**/*.{ex,exs}"],
    integrity: [kits: ["packages/*/test_kit/**/*.ex"]],
    seams: "ops/seams.exs",
    declared: "ops/declared_rules.exs",
    http: {Lagrange.Http, "packages/lagrange_kernel/lib/lagrange/http.ex"},
    owner: [
      module: Lagrange.Owner,
      file: "packages/lagrange_resource/lib/lagrange/owner.ex",
      key: :lagrange_owner
    ],
    stages: [
      runner: Lagrange.Engine.StageRunner,
      supervisor: Lagrange.Engine.StageSupervisor,
      stop: "Lagrange.Engine.Test.stop_started_by"
    ],
    workspace_io: [
      lib: "packages/*/lib/**/*.ex",
      allowed: %{
        "packages/lagrange_model_access/lib/lagrange/model_access/api.ex" => "harness, task 4.1",
        "packages/lagrange_model_access/lib/lagrange/model_access/cli.ex" => "harness, task 4.1",
        "packages/lagrange_model_access/lib/lagrange/model_access/cli/input.ex" =>
          "harness, task 4.1",
        "packages/lagrange_model_access/lib/lagrange/model_access/cli/launch.ex" =>
          "harness, task 4.1",
        "packages/lagrange_model_access/lib/lagrange/model_access/cli/stream.ex" =>
          "harness, task 4.1"
      }
    ],
    hygiene: [
      rows: LagrangeGen.TestHygiene,
      projects: ["packages/*"],
      clock: ["packages/lagrange_engine/lib/**/*.ex"],
      practices: "docs/agents/testing-practices.md",
      since: "hold-every-test-tree-to-one-hygiene-rule-set"
    ]
  ],
  maintain: [
    fix: ["mix gatehouse.api --write"],
    steps: [
      {"ceilings",
       run: ["mix gatehouse.complexity --write", "mix gatehouse.surface --write"], keep: :lowering},
      {"deps.update", run: ["mix deps.update --all", "mix deps.unlock --unused"]},
      {"codemap", run: ["mix gatehouse.codemap --write"]},
      {"unused surface", run: ["mix gatehouse.surface --write"], keep: :report},
      {"registries", run: ["mix gatehouse.registries"], keep: :report},
      {"canary", run: ["mix lagrange.canary"], keep: :report},
      {"dead functions", keep: :deletions}
    ]
  ],
  stores: [
    %{
      id: "browser-options",
      path: "<render-dir>/options.json",
      class: "local",
      schema: "render options",
      writer: "LagrangeBrowser.Render.Browser",
      readers: "LagrangeBrowser.Render.Browser",
      retention: "the render",
      merge: "none",
      legacy: true
    },
    %{
      id: "browser-render",
      path: "<render-dir>/render.json",
      class: "local",
      schema: "render result",
      writer: "the render script",
      readers: "LagrangeBrowser.Render.Browser",
      retention: "the render",
      merge: "none",
      legacy: true
    },
    %{
      id: "browser-resources",
      path: "<render-dir>/resources.json",
      class: "local",
      schema: "render resources",
      writer: "LagrangeBrowser.Render.Resources",
      readers: "the render script",
      retention: "the render",
      merge: "none",
      legacy: true
    },
    %{
      id: "upgrade-message",
      path: "tmp/lagrange_upgrade_message.txt",
      class: "local",
      schema: "commit message",
      writer: "mix lagrange.upgrade",
      readers: "mix lagrange.upgrade",
      retention: "the upgrade",
      merge: "none",
      legacy: true
    },
    %{
      id: "dep-changelog",
      path: "<dep>/CHANGELOG.md",
      class: "truth",
      schema: "changelog",
      writer: "a person",
      readers: "mix lagrange.upgrade",
      retention: "the package",
      merge: "rewrite"
    },
    %{
      id: "product-readme",
      path: "README.md",
      class: "truth",
      schema: "readme",
      writer: "mix lagrange_gen.new, then a person",
      readers: "every agent and person",
      retention: "the project",
      merge: "rewrite"
    },
    %{
      id: "usage-rules",
      path: "usage-rules.md",
      class: "truth",
      schema: "usage rules",
      writer: "mix lagrange_gen.new, then a person",
      readers: "every agent",
      retention: "the project",
      merge: "rewrite"
    },
    %{
      id: "tenancy-export",
      path: "<export-dir>/manifest.json",
      class: "local",
      schema: "tenant export manifest",
      writer: "Lagrange.Tenancy.Export",
      readers: "the tenant import",
      retention: "the export",
      merge: "none",
      legacy: true
    },
    %{
      id: "cli-memory",
      path: "<session-home>/memory/MEMORY.md",
      class: "preference",
      schema: "memory index",
      writer: "Lagrange.ModelAccess.Cli.Launch",
      readers: "the CLI session",
      retention: "the session",
      merge: "none"
    },
    %{
      id: "idle-db",
      path: "_build/test/idle_db.tsv",
      class: "local",
      schema: "idle database",
      writer: "LagrangeTestKit.IdleDb",
      readers: "LagrangeTestKit.IdleDb",
      retention: "the checkout",
      merge: "none"
    },
    %{
      id: "network-guard",
      path: "_build/test/network_guard.log",
      class: "local",
      schema: "refused connections",
      writer: "LagrangeTestKit.NetworkGuard",
      readers: "a person",
      retention: "the checkout",
      merge: "none"
    },
    %{
      id: "testing-doc",
      path: "docs/agents/testing.md",
      class: "truth",
      schema: "tier table",
      writer: "mix lagrange_test_kit.tier_table",
      readers: "every agent and person",
      retention: "the project",
      merge: "rewrite"
    }
  ],
  append_only: ["docs/agents/measurements.md", "openspec/lessons.tsv"],
  # The intent files an agent does not edit (verification/FR-1337).
  readonly: [
    "openspec/lessons.tsv",
    "openspec/specs/**",
    "openspec/changes/*/contract.yaml",
    "openspec/principles.md",
    "packages/gatehouse_openspec/priv/openspec/principles.md"
  ],
  extensions: [Gatehouse.OpenSpec, Lagrange.Loop.Config],
  openspec: [
    root: "openspec",
    # The notes a ticked behaviour task carries (verification/FR-1337).
    tick_requires: ["Fault-injection:", "Caught-by:"],
    trees: ["packages", "ops"],
    source_dirs: ["lib", "test_kit", "dev", "priv/repo", "test/support"],
    sources: ["ops/lib"],
    unlinked: "ops/baselines/unlinked_scenarios.baseline",
    # One readability cap for every living spec (verification/FR-071,
    # owner decision 1); no per-spec rows.
    spec_cap: 160_000,
    lock: "openspec/specs/obligations.lock",
    refs: "ops/baselines/spec_refs.baseline",
    cited: "ops/baselines/cited_ids.tsv",
    proposed_contract: "proposed/contract.yaml",
    # Sibling checkouts a platform draft's first consumer may name
    # (`verification/FR-058`). A relative root resolves against the main
    # checkout, so every linked worktree looks in the same place; a root
    # not on disk, as in CI, is reported `not checked: <root>`.
    consumer_roots: ["../axonn-elixir", "../reelsberry", "../resher"],
    # A draft created on or after this date declares `metric: NAME
    # lower|higher` (`verification/FR-1380`); older drafts keep their prose.
    metric_from: "2026-12-04",
    # Files an open change keeps on purpose (`verification/FR-1070`):
    # patches a person applies, probe scripts and a back-translation check.
    change_files: [extensions: [".patch", ".ed"], dirs: ["patches", "probe", "check"]],
    # The weekly report's targets (verification/FR-1134, design D6).
    metrics_targets: "ops/baselines/metrics.tsv",
    # The dependency-chain ceilings `--chains --write` only lowers (verification/FR-1295).
    chain_ceilings: [
      waiting_share: "ops/baselines/blocked_share.ceiling",
      longest_chain: "ops/baselines/longest_chain.ceiling"
    ]
  ]
]
