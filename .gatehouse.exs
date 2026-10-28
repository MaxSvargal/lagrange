[
  gates: Ops.Gates,
  planner: Ops.DiffScope,
  table: "docs/agents/gates.md",
  docs: [
    paths: ["CLAUDE.md", "docs/agents/*.md"],
    count: "docs/agents/rules.count",
    bytes: "docs/agents/bytes.ceiling",
    unenforced: "docs/agents/unenforced-rules.ceiling"
  ],
  tests: [
    sources: [
      "packages/*/{lib,dev,test}/**/*.ex",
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
      "ops/test/test_helper.exs"
    ],
    app_depth: 2,
    serial_tags: [:machine_global],
    shared_tags: [:tmp_dir, :integration_docker, :a11y, :playwright],
    store: "lagrange-test-passes",
    lanes: Ops.Lanes,
    rule_tests: "ops/baselines/rule_tests.tsv"
  ],
  bookkeeping: [
    kinds: [
      register: ["ops/baselines/pipeline_stages.tsv"],
      lock: ["openspec/specs/obligations.lock"],
      surface: ["**/studio-surface.ceiling"],
      prose: ["**/prose.ceiling"],
      bytes: ["**/bytes.ceiling", "**/options.ceiling"],
      keyed: ["**/test.ceiling"],
      package_surface: ["packages/*/surface.baseline"],
      scalar: ["**/*.ceiling"],
      baseline: ["ops/baselines/*.tsv"]
    ],
    hints: %{
      "openspec/specs/obligations.lock" => "mix gatehouse.openspec.lock --write",
      "ops/baselines/compile_connected.tsv" =>
        "mix gatehouse.compile_connected --write --allow-raise"
    }
  ],
  compile_connected: [baseline: "ops/baselines/compile_connected.tsv"],
  boundary: [
    baseline: "ops/baselines/boundary_opt_outs.tsv",
    apps: "packages/*",
    uses: ["Boundary", "Lagrange.Domain"],
    exemptions: "ops/baselines/boundary_exemptions.tsv",
    roots: "packages/*"
  ],
  package_surface: [
    packages: "packages/*",
    consumers: ["packages/*"],
    os_env_exempt: [
      "packages/gatehouse/lib/**/*.ex",
      "packages/lagrange_test_kit/lib/**/*.ex",
      "packages/*/lib/lagrange/test_kit/**/*.ex",
      "packages/*/lib/mix/**/*.ex",
      "packages/lagrange_ai/lib/**/*.ex",
      "packages/lagrange_app/lib/lagrange_app/env.ex",
      "packages/lagrange_resource/lib/lagrange/env.ex",
      "packages/lagrange_engine/lib/lagrange/engine/executor/recording/secrets.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/cli/env.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/cli/stream.ex",
      "packages/lagrange_model_access/lib/lagrange/model_access/credentials/env.ex",
      "packages/lagrange_platform/lib/lagrange/platform_release_database.ex",
      "packages/lagrange_platform/lib/lagrange/storage/repository/availability.ex"
    ],
    old_name: "AXONN_\\w*|axonn[-_.]\\w*",
    old_name_allowed: [
      "AXONN_AI_",
      "AXONN_DB_",
      "AXONN_SECRET_KEY_BASE",
      "AXONN_PREVIEW_FRAME_ANCESTORS"
    ]
  ],
  mutation: [recorder: Gatehouse.OpenSpec.MutationRecorder],
  shell: [
    operator: ["ops/scripts/**/*.sh", "packages/lagrange_host/priv/**/*.sh"],
    scripts: [],
    accounts: [
      "packages/lagrange_host/priv/bin/**/*.sh",
      "packages/lagrange_host/priv/ansible/roles/*/tasks/**/*.yml"
    ]
  ],
  extensions: [Gatehouse.OpenSpec],
  openspec: [
    root: "openspec",
    trees: ["packages", "ops"],
    source_dirs: ["lib", "dev", "priv/repo", "test/support"],
    sources: ["ops/lib"],
    unlinked: "ops/baselines/unlinked_scenarios.baseline",
    bytes: "openspec/specs/bytes.ceiling",
    lock: "openspec/specs/obligations.lock",
    refs: "ops/baselines/spec_refs.baseline"
  ]
]
