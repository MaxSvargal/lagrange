## Context

`SpecRefs` resolves backticked module names in specs against the tree.
The derived roadmap computes each change's dependency closure and reports
a dangling dependency or a cycle (`verification/FR-1012`). The watch
needs to know which approved changes may run side by side
(`coding-loop/FR-016`).

## Decisions

- **The adder is the contract's `resources:`.** It is the one place a
  change says, in structure, which modules it creates. Prose mentions
  are only read as uses, never as definitions, so a sentence cannot
  create a dependency.
- **Uses are every backticked module in the change's artifacts**, plus
  each contract relationship's `destination:`. `SpecRefs.refs/2` reads
  only `specs/**/*.md` and keeps its prose reader private, so it gains a
  public function over any text.
- **Defined means the exact name.** `SpecRefs`' resolver accepts any run
  of segments of a defined module and any loaded beam, so `App.Ledger`
  would count as defined when `X.App.Ledger.Y` exists. The finding
  resolves against the exact module names `ScenarioLinks.definitions/3`
  returns.
- **Contracts are parsed as YAML.** The tree reads `.openspec.yaml` raw
  and `status:` by regex; nested `resources:` needs a parser, so the
  contract is read through `yaml_elixir` as `Gatehouse.OpenSpec.Metadata`
  does (`verification/FR-1024`).
- **Reachable, not direct, and never a cycle.** A dependency reached
  through another is enough; `--fix` adds the adding change itself, after
  checking the cycle rule of `verification/FR-1012`.
- **Two adders are a finding of their own.** Two open contracts adding
  one module is a conflict a person settles.
- **A warning for a person, a block for an agent.** The finding reads
  prose, so it can be wrong; a person's commit should not stop on a
  guess, while an agent's should, since a person reads the warning
  later and an agent's work would build on the missing order.
  `verification/FR-1012` lives in another draft, so the finding stays a
  requirement of its own rather than a change to that one.
- **Shape locks only, from the contract.** A `modified` or `removed`
  resource changes a shape: attributes, relationships, identities, the
  state machine, or actions, where an added action is a new posting
  branch. RESHER's contracts already record that (2026-11-05: over 260
  modified resources, each listing which of those changed). Two such
  changes to one resource collide in migrations and in the posting code,
  so the lock is exclusive.

- **Write locks are shared, shape locks exclusive (`verification/FR-1032`).**
  A shape change and a repost of the same register collide; two reposts
  do not. The contract says which rows a change writes under `writes:`
  with a reason, since the code is not written yet. The deferral below
  is lifted: its trigger is met (see Deferred).

## Reuse record

- `Gatehouse.OpenSpec.SpecRefs` for module names; `ScenarioLinks`'
  definitions for the exact names.
- `Gatehouse.OpenSpec.Metadata` and `yaml_elixir` (`verification/FR-1024`).
- The roadmap's closure and cycle rule (`verification/FR-1011`, `FR-1012`).
- The contract grader moved into `gatehouse_openspec` by
  `keep-one-copy-of-the-tooling`.

## Risks / Trade-offs

- **A module named only as an example** creates a finding. The change
  writes it in a fenced block, which `SpecRefs` already skips.
- **Two loops may post into one register at once** when neither changes
  its shape. The finish's rebase and gate still run, and a person marks
  such a change `exclusive:` (`derive-the-roadmap-from-change-metadata`).

## Enforcement

Status check findings and the locks task, each tested per scenario.

## Deferred

By the owner's simplification review (2026-11-05):

- **Write locks and the `writes:` contract key** (was
  `verification/FR-1025/S2` to `S4`). Trigger met on 2026-11-05: RESHER
  runs lanes side by side, and four of its changes (33, 47, 48, 93) keep
  a hand-set `exclusive:` flag only because no write lock exists
  (RESHER `openspec/changes/158-derive-change-locks-from-contracts/design.md:7`,
  `:43-51`, task 4.2). Now `verification/FR-1032`. The original
  reasoning follows. A shared write lock matters only
  when several loops run side by side on one register; one loop runs at a
  time today. Build it when a product runs parallel loops and two of them
  post into one register.
- **Resource owners** (was `verification/FR-1019`, `openspec: [owners:]`
  and the owner check in `approve`). No product names owners yet. Build
  it when a product has more than one person approving changes and names
  who owns which resources.

With owners gone this draft no longer needs the approve command, so
`depends_on` names `grade-what-an-agent-changed`, which defines
`GATEHOUSE_ACTOR`, instead of `keep-people-on-the-specs-and-agents-on-the-code`.

## Open Questions

None.
