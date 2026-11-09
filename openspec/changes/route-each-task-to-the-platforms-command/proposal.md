## Why

Agents re-invent what the platform already does, because nothing in
their execution path tells them it does. Three incidents of 2026-11-07:

- **A dev server set up by hand.** The orchestrator, working from a
  product repository (RESHER), prepared a server for coding loops
  (`130.17.17.61`) with hand-written shell scripts for the bootstrap,
  a PostgreSQL upgrade and the loop start, and hit five failures.
  `lagrange_host` already has the Ansible roles (toolchain, databases,
  accounts, access), the Molecule scenarios, `mix host.converge`, `mix
  host.probe` and `mix host.pg_upgrade`. Three causes:
  `packages/lagrange_host/usage-rules.md` opens with "A product's
  production host", so a dev server looked out of scope; the usage rules
  describe a package once it is picked, and nothing answers "I need to
  do X: which platform command does it?"; and a product repository does
  not load Lagrange's `CLAUDE.md`.
- **Eight bridges drafted around the loop.** RESHER's change 166
  proposed eight product-side bridges around `lagrange_loop`, because
  the loop's `README.md` (18 lines) and `usage-rules.md` (21 lines) do
  not say how a product adopts it.
- **A rule that landed green on a violating tree.** Production code
  called the test kit, and a new test rule landed green while the tree
  still broke it: a test-hygiene row refuses only a hit on a line the
  diff adds, and the hits already in the tree are reported against a
  ceiling, never refused.

MEASURED 2026-11-07 on `lane/land-2` at `d59970270`:

- 0 of the 23 packages with a `lib/` say in their usage rules which
  tasks they own; none has a "use when" line.
- `lagrange_host` ships 13 Mix tasks; its usage rules name 10.
  `host.pg_upgrade`, the task the orchestrator re-wrote as a script, is
  one of the 3 they omit (with `host.escrow_init` and `host.graders`).
- The one skill a product gets for the whole platform,
  `lagrange-framework`, has a fixed description in
  `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex` that
  names pipelines, resources, payments and the test kit, and none of
  "host", "server", "Ansible" or "loop". A prompt "set up a server"
  triggers no Lagrange skill.

Lagrange's own `docs/agents/skills.md` states the rule this change
follows: "A constraint in a prompt is a request; one in the execution
path is a control." More documentation is a request. This change makes
the routing data, checks it, puts it where a product agent's skills
trigger, refuses the hand-rolled replacement at the moment it is
written, and counts what still gets through.

## What Changes

- **Each package declares the tasks it owns** (`platform/FR-221`). A
  `## Tasks` table in every package's `usage-rules.md`: "Use when"
  phrases, the command or entry point to run, and the hand-rolled
  replacements it makes unnecessary, as literal tokens. A source rule
  fails on a package with no table, an empty cell, a `mix` command no
  task defines, and a Mix task with a `@shortdoc` that no row names.
  `lagrange_host`'s usage rules open with every host a product or the
  platform runs (production, staging, a dev or loop server), and
  `lagrange_loop`'s with a product running its own changes.
- **One routing table and one skill from it** (`platform/FR-222`).
  `mix gatehouse.brief --tasks [PHRASE]` prints every row the project
  resolves, ranked by the phrase. `--write` generates the skill
  `lagrange-tasks` in `gatehouse_openspec`'s `usage-rules/skills/`,
  whose description is built from the rows' "Use when" phrases, so a
  product agent's skill triggers on "set up a server", "provision a
  host", "Ansible" or "run the loop for my product" without knowing a
  package name. It reaches a product through the plugin and through
  `usage_rules`' `package_skills: [:gatehouse_openspec]`, which
  `lagrange_gen.install` already writes. A `precommit` step fails when
  the skill lags the tables. The orchestrator and lane-protocol skills
  run `mix gatehouse.brief --tasks` before writing a script or a module
  that bridges a platform seam.
- **The routing is measured** (`platform/FR-223`). The skill ships
  `evals/evals.json`: task prompts from the incidents, each with the
  command it expects, and one prompt the platform does not cover. A
  deterministic tier in the plugin test ranks each prompt against the
  table; the live tier of `verification/FR-1061` runs them in a fixture
  product that does not load Lagrange's `CLAUDE.md`.
- **A source rule refuses a hand-rolled replacement**
  (`verification/FR-1154`). `Gatehouse.SourceRules.PlatformBypass`
  reads the same tables and fails on a script line or module holding a
  routed token outside the package that declares it, naming the
  command. It runs in Lagrange's `precommit`, in a product's `precommit`
  once listed (the installer lists it), and so in the canary's
  `precommit --all` over each product.
- **A hook refuses the script as it is written** (`verification/FR-1155`).
  A `PreToolUse` hook of the plugin denies a `Write` or `Edit` of a
  shell script that holds a routed token, naming the command, and adds
  one context line, once per row per session, to a `Bash` command that
  holds one. This is the only control that sees a script kept outside
  the repository, as the orchestrator's were.
- **Bypasses are counted** (`verification/FR-1156`). The hook, the
  source rule and a reviewer's confirmed finding append one
  `platform_bypass` event each, with the stage and the row and no text;
  `mix gatehouse.metrics` prints them per stage per week.
- **A rule change is judged on the whole tree** (`verification/FR-1157`).
  When the diff changes a source rule module or the test-hygiene rows,
  the `source_rules` step runs whatever else the diff touches, and it
  fails on every existing hit of a rule it changed unless the same diff
  writes that rule's ceiling row with the count. A rule can no longer
  land green over hits nobody counted.

## Non-Goals

- Closing the loop's adoption gaps or documenting adoption.
  `let-a-product-run-its-own-development-through-the-loop`
  (`lane/product-loop`) owns `lagrange_loop`'s README section and the
  rest of its usage rules; this change adds only the loop's `## Tasks`
  table and its opening scope line.
- Converging a loop host. `converge-a-loop-host-in-one-command`
  (`lane/loop-host`) owns `kind: :loop_host`, the `loop` play and `mix
  host.probe --loop`. This change routes "set up a dev or loop server"
  to `mix host.converge` as it is today; that change adds its own row
  when its command lands.
- Routing by a model. The ranking is word overlap over declared
  phrases; whether an agent follows it is what the live eval measures.
- One skill per package. Twenty-three descriptions in every product
  session cost context for little gain; one `lagrange-tasks` skill
  carries the operational rows, and `lagrange-framework` keeps the code
  rules.
- A routing table for a product's own modules. A product may add a
  `## Tasks` table to its own `usage-rules.md`; nothing requires it.
- Blocking a `Bash` command. A command is often diagnosis; the hook
  adds context to it and refuses only the script, which is what
  repeats.

## Metric

- Platform bypasses confirmed in review, per week: not measured yet
  (no `platform_bypass` stage exists). The first four weeks are the
  baseline; the target is zero by the fourth week after the hook ships,
  with the hook and rule stages carrying the catches.
- Live routing eval: share of prompts whose expectations hold in two
  runs of three, per `verification/FR-1061`: not measured yet; target
  every prompt.
- Deterministic routing eval: every prompt's expected command ranked
  first. MEASURED 2026-11-07: no table exists, so 0 of the prompts.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-221` to `platform/FR-223`.
- `verification`: adds `verification/FR-1154` to `verification/FR-1157`.

## Impact

- Every `packages/*/usage-rules.md`: a `## Tasks` table;
  `lagrange_host` and `lagrange_loop` also change their opening line.
- `packages/gatehouse`: `Gatehouse.Tasks` (parse, rank, generate),
  `mix gatehouse.brief --tasks [PHRASE] [--write]`, the
  `task_routing` step in `Gatehouse.Steps`,
  `Gatehouse.SourceRules.PlatformBypass`, the whole-tree rule of
  `Gatehouse.SourceRules.TestHygiene` and the step's paths.
- `packages/gatehouse_openspec`: the generated
  `usage-rules/skills/lagrange-tasks/` (`SKILL.md`,
  `references/bypass.tsv`, `evals/evals.json`), the hook
  `priv/claude_plugin/scripts/bypass-guard.sh` and its `hooks.json`
  entry, one paragraph each in the `lagrange-orchestrator`,
  `lagrange-lane-protocol` and `lagrange-reviewer` skills, and the
  metrics report's review section.
- `packages/lagrange_gen`: the installer's default `.gatehouse.exs`
  gains the `source_rules` step with `PlatformBypass`.
- `ops/` (`lagrange_ops`): the `package_tasks` rule in `Ops.Gates.SourceRules.UsageRules`;
  `task_routing` in `Ops.Gates`; `.gatehouse.exs` gains `tasks:` and the
  rule module.

## Consumers

- RESHER (`docs/agents/dev-server.md`): its orchestrator and lanes
  load the plugin, so they get the `lagrange-tasks` skill and the hook
  with no change to RESHER's tree;
  the hand setup recorded in RESHER's `docs/agents/dev-server.md` is the
  case the eval's first prompt reproduces. Once RESHER depends on
  `gatehouse`, it lists `Gatehouse.SourceRules.PlatformBypass` in its
  `.gatehouse.exs`.
  Cost: one line in `.gatehouse.exs`, and a seam row for each script the
  rule finds that it keeps on purpose.
- Axonn, Reelsberry: the same plugin and the same line; the canary's
  `precommit --all` reports the rule's findings per product before they
  pin the version that adds it.
  Cost: one line, plus seam rows or deletions for the scripts it finds.
  Escape hatch: a seam row in the product's seams file permits a file
  with a reason, and `LAGRANGE_BYPASS_GUARD=off`, set by the person who
  starts the session, turns the hook off.
