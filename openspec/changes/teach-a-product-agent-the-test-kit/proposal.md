## Why

The owner asked on 2026-11-26 (translated) to finish the declarative test kit
and its documentation for agents before a RESHER product batch is written on
the new API. An agent writing tests in a product learns the kit from three
places: the usage rules each kit package ships, the README surface table of
`lagrange_test_kit`, and the plugin skills. None of them gives the whole
picture, and some of their text is wrong.

- The plugin ships three skills, for the lane, the orchestrator and the
  reviewer (`packages/gatehouse_openspec/test/claude_plugin_test.exs:149`
  reads the manifest's two skill directories). None names a derived suite,
  a lock or a kit helper. An agent finds the kit only if it already knows
  which package's usage rules to open.
- The test kit's usage rules say only the entries of `LagrangeTestKit.surface/0`
  are public and that `package_surface` refuses a call to any other
  (`packages/lagrange_test_kit/usage-rules.md:3`). The same file then
  recommends `Within.until` and `Load.scale/1`
  (`packages/lagrange_test_kit/usage-rules.md:20`, `packages/lagrange_test_kit/usage-rules.md:89`),
  which are not surface entries but modules of `tier: :public`
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/within.ex:7`,
  `packages/lagrange_test_kit/lib/lagrange_test_kit/load.ex:15`). The
  surface list itself is at `packages/lagrange_test_kit/lib/lagrange_test_kit.ex:28`.
- The tenant isolation rules say the isolation kit is compiled from
  `test/support` and is not part of the published package
  (`packages/lagrange_resource/usage-rules/tenant_isolation.md:157`). The
  package compiles `test_kit` and ships it
  (`packages/lagrange_resource/mix.exs:25`, `packages/lagrange_resource/mix.exs:31`).
- A count over the snapshots on `lane/kitmerge-1126` (design.md, Evidence)
  finds about 200 public kit functions that no usage-rules file names, among
  them the whole drive API of `Lagrange.Engine.Test`, `Lagrange.Resource.Test.Transitions`
  and `Lagrange.TestKit.Scope`. Nothing fails when a kit adds one more.

## What Changes

- **`testing/FR-1566`: a `lagrange-test-kit` skill in the plugin.** Six
  sections: the declarations the derived suites read, each derived suite and
  what it proves, the helpers, the locks and ceilings, replacing a hand test
  by a derived key, and running the suites focused. It routes to each kit
  package's usage rules instead of restating them, so `usage_rules.sync`
  keeps generating the rule text a product's agent reads
  (`verification/FR-055`, `verification/FR-990`).
- **`testing/FR-1567`: every public kit function is named in a usage rule.**
  A `source_rules` rule `kit_usage_rules` reads the kit snapshots and fails a
  public function its package's usage rules do not name.
- **The usage-rules gaps this change owns** (tasks 3.1 to 3.4): the surface
  rule, the stale isolation text, the `hand_lines --write` wording, the
  lock and gate configuration, the engine and kernel kits' functions, and a
  "derived suites" section in the resource and test kit rules.

## Non-Goals

- The surface docs of `derive-a-products-tests-from-its-declarations`, a draft
  whose task 7.1 adds its own modules, functions and mix tasks to each
  package's surface list, README and usage rules (`testing/FR-055`). This
  change lists the gaps that task must close (design.md, D4) and builds after
  it. Its gaps: the nine callbacks of `Lagrange.Examples.Product` and the
  kernel default; `Lagrange.Examples.Flows` and `examples_flows:`; the
  `resources:`, `skip:` and `product:` options of `Lagrange.Examples.Domain`;
  `expected:` and `written:` of `Lagrange.Examples.Matrix`; the
  `config :lagrange_resource, Lagrange.Examples, gate:, runs:` profile and
  `touched:`; `Lagrange.TestKit.Laws.assert_laws/2` and its options;
  `Lagrange.TestKit.Scope`'s `as/2`, `elsewhere/1` and `build/3`;
  `ScreenActions`' `seed:` and `sign_in:`; `mix lagrange.examples.write` in
  the resource README; and the bookkeeping kinds of `hand_lines.ceiling`,
  `access.matrix` and `derived.lock` in gatehouse's rules.
- The generated part of each DSL package's usage rules that
  `derive-verification-from-declarations` writes between markers
  (`verification/FR-1250`): the new rule lines go outside the markers.
- A second copy of the rules in the skill. The skill names where a rule is;
  the rule lives once.
- The skill of a product: a product's `.claude/skills/` stays what
  `usage_rules.sync` writes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: `testing/FR-1566` and `testing/FR-1567`.

## Consumers

- Lagrange: the kits' own usage rules, `packages/lagrange_test_kit/usage-rules.md` and `packages/lagrange_resource/usage-rules/verification.md`, are what a lane agent reads when it writes a kit suite; the skill routes to them and the rule keeps them whole.
- RESHER: the product batch the owner plans on the new kit API is written by agents that read the generated skills of `lagrange_test_kit` and `lagrange_resource` and, in a lane, the plugin's skills.

Cost: one skill file, one `source_rules` rule over two snapshot kinds, and rule lines for about 200 functions.
Escape hatch: a function named in no rule is a finding of one step only; a kit can move a helper behind `tier: :internal` instead of documenting it.

## Impact

- Apps: `gatehouse_openspec` (the skill and its test), `ops` (the rule and
  its test), and the usage rules of `lagrange_test_kit`, `lagrange_test_kit_web`,
  `lagrange_resource`, `lagrange_engine` and `lagrange_kernel`.
- A kit that adds a public function must name it in its usage rules in the
  same commit, or the precommit's `source_rules` step fails.
