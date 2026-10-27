[
  gates: Ops.Gates,
  planner: Ops.DiffScope,
  table: "docs/agents/gates.md",
  docs: [
    paths: ["CLAUDE.md", "docs/agents/*.md"],
    count: "docs/agents/rules.count",
    bytes: "docs/agents/bytes.ceiling",
    unenforced: "docs/agents/unenforced-rules.ceiling",
    forbidden: [
      {"docs/how-to/**/*.md", "^\\s*ansible-playbook ",
       "run a host action through its `mix host.*` task, not ansible-playbook"},
      {"docs/how-to/**/*.md", "[a-z]+@[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+",
       "name no host address: `mix host.*` takes it from the inventory"}
    ]
  ],
  tests: [
    sources: [
      "{apps,packages}/*/{lib,dev,test}/**/*.ex",
      "{apps,packages}/*/test/support/**/*.exs",
      "ops/lib/**/*.ex",
      "ops/test/support/**/*.ex"
    ],
    tests: ["{apps,packages}/*/test/**/*_test.exs", "ops/test/**/*_test.exs"],
    exclude: ["**/promoted/**/support/**"],
    globals: [
      "mix.lock",
      "config/**",
      "{apps,packages}/*/priv/repo/migrations/**",
      "{apps,packages}/*/priv/repo/splits.exs",
      "apps/*/test/test_helper.exs",
      "ops/test/test_helper.exs"
    ],
    app_depth: 2,
    serial_tags: [:machine_global],
    shared_tags: [:tmp_dir, :integration_docker, :a11y, :playwright],
    machine_shared: [
      AxonnWeb.BrowserCase,
      AxonnWeb.ResponsivenessConformance,
      ~r/^\s*use\s+LagrangeWeb\.Journey\s*,[^\n]*\bbrowser:\s*true\b/
    ],
    ports: "ops/engine_ports.exs",
    store: "axonn-test-passes",
    lanes: Ops.Lanes,
    parts: [product: ["apps/axonn", "apps/axonn_web", "apps/axonn_admin"], platform: :rest],
    rule_tests: "ops/baselines/rule_tests.tsv"
  ],
  bookkeeping: [
    kinds: [
      register: ["ops/baselines/pipeline_stages.tsv", "apps/*/priv/flow_steps.register"],
      ledger: ["openspec/promoted.tsv", "openspec/changes/archive/INDEX.tsv"],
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
      "openspec/changes/archive/INDEX.tsv" => "mix gatehouse.openspec.archive_index --write",
      "ops/baselines/domain_graph.tsv" => "mix ops.domain_graph --write-baseline",
      "ops/baselines/compile_connected.tsv" =>
        "mix gatehouse.compile_connected --write --allow-raise"
    }
  ],
  compile_connected: [baseline: "ops/baselines/compile_connected.tsv"],
  skill_budget: [router: ".claude/skills/axonn/SKILL.md", marketplaces: ["pawl"]],
  boundary: [
    baseline: "ops/baselines/boundary_opt_outs.tsv",
    apps: "{apps,packages}/*",
    uses: ["Boundary", "Lagrange.Domain"],
    exemptions: "ops/baselines/boundary_exemptions.tsv",
    roots: "{apps,packages}/*"
  ],
  package_surface: [packages: "packages/*", consumers: ["apps/*", "packages/*"]],
  mutation: [recorder: Gatehouse.OpenSpec.MutationRecorder],
  shell: [
    operator: [
      "ops/*.sh",
      "ops/{ansible,caddy,ci,deploy,dev,host,scripts}/**/*.sh",
      "packages/lagrange_host/priv/**/*.sh"
    ],
    scripts: [".claude/hooks/*.sh", ".loop/*.sh", "docker/*.sh"],
    accounts: [
      "ops/{host,deploy}/**/*.sh",
      "packages/lagrange_host/priv/bin/**/*.sh",
      "ops/ansible/roles/*/tasks/**/*.yml",
      "packages/lagrange_host/priv/ansible/roles/*/tasks/**/*.yml"
    ]
  ],
  graph: [
    layers: "ops/layers.exs",
    contexts: "ops/contexts.exs",
    baseline: "ops/baselines/domain_graph.tsv",
    namespace: [Axonn, Lagrange],
    sources: [Ops.DomainGraph, Ops.ContextExports, Ops.ReferenceLayers]
  ],
  extensions: [Gatehouse.OpenSpec],
  openspec: [
    root: "openspec",
    trees: ["apps", "packages", "ops"],
    source_dirs: ["lib", "dev", "priv/repo", "test/support"],
    sources: ["ops/lib"],
    unlinked: "ops/baselines/unlinked_scenarios.baseline",
    bytes: "openspec/specs/bytes.ceiling",
    lock: "openspec/specs/obligations.lock",
    refs: "ops/baselines/spec_refs.baseline"
  ]
]
