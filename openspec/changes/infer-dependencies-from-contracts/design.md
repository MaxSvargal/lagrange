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
- **Two lock kinds, both from the contract.** A `modified` or `removed`
  resource changes a shape: attributes, relationships, identities, the
  state machine, or actions, where an added action is a new posting
  branch. RESHER's contracts already record that (2026-11-05: over 260
  modified resources, each listing which of those changed). Two such
  changes to one resource collide in migrations and in the posting code,
  so the lock is exclusive. Writes are not recorded anywhere: a change
  that posts into an existing register without changing it lists nothing.
  `writes:` records them at the top level, outside `resources:`, because
  a written resource has no delta to grade. A write lock is shared; only
  the watch decides how many holders, and only for `critical` changes.
- **Owners guard shapes, not writes.** Changing a resource's shape is
  where the person who knows it must look; writing through its actions is
  what the actions exist for. A standing rule never meets an owner: a
  maintenance draft has no contract and so no lock.

## Reuse record

- `Gatehouse.OpenSpec.SpecRefs` for module names; `ScenarioLinks`'
  definitions for the exact names.
- `Gatehouse.OpenSpec.Metadata` and `yaml_elixir` (`verification/FR-1024`).
- The roadmap's closure and cycle rule (`verification/FR-1011`, `FR-1012`).
- The approve command (`verification/FR-1008`); the contract grader moved
  into `gatehouse_openspec` by `keep-one-copy-of-the-tooling`.

## Risks / Trade-offs

- **A module named only as an example** creates a finding. The change
  writes it in a fenced block, which `SpecRefs` already skips.
- **A contract that omits a write** lets two critical loops write one
  register at once. The finish's rebase and gate still run, and the
  warning names every critical contract without `writes:`.

## Enforcement

Status check findings, the grader's exit 3 and the approve refusal, each
tested per scenario.

## Open Questions

None.
