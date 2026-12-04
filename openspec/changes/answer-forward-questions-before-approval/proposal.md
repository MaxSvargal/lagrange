## Why

A drafted design states how a change works today and stops there. It does
not say what the change costs at the size it runs at, what bounds its
processes, what it does when it calls itself, or which number shows it
working. Five defects of one week (all MEASURED 2026-11-17) each trace to one
such unanswered question:

- **Recursion and resource bounds.** A test of `make-the-commit-the-gate` ran
  the pre-commit hook in a temporary repository. The hook started a beam that
  committed again, and the loop fork-bombed the Mac: more than 150 beams, load
  211 on 14 CPUs.
- **Observability.** dev1 built 0 of 75 checkouts from the warm seed (median
  1323 s per checkout) because the host profile template had no `slots` key,
  so `pool/1` at `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex:294`
  returned no pool. No metric showed the 0% hit rate.
- **Complexity and load budget.** `mix gatehouse.openspec.check` took 228 s,
  78 s of it in disk globs run once per ref through a nested 754 MB worktree.
- **Public interface.** Every RESHER nightly was red: `lagrange-prepush
  --nightly` runs `mix test.tiers` in products that do not define it.
- **Load budget.** `mix precommit` ran 537 times in 3 days, and
  `boundary.packages` ran 464 of them at 87 s each on unchanged inputs.

A prose rule ("think ahead") does not hold. The questions belong in the
template, the gate checks that each is answered, and the reviewer judges the
answers.

Drafts also repeat each other. On 2026-11-17 the tree holds 260 approved and
unstarted changes, 36 in progress and 6 drafts, and nothing tells a drafter
which of them already cover its topic.

The same week, three drafts turned red only at push: the citations check
runs in `mix openspec.check`, not in `mix precommit`. Its pattern at
`packages/gatehouse_openspec/lib/gatehouse/open_spec/citations.ex:17` needs an
extension, so a citation of an extensionless script line, such as
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:546`,
is never resolved.

## What Changes

- **A `## Forward review` section in the design template.** The lagrange
  schema's `design.md` template gains fixed `###` headings: Related changes, Options (opening `One-way door:` or `Two-way door:`),
  Load and time budget, Complexity, Resource bounds, Recursion and re-entry,
  Failure and degraded mode, Security and tenancy, Public interface,
  Observability, Second and third step, and an optional Grounding.
- **A presence check** (`verification/FR-1304`): `mix openspec.check` fails a
  change created on or after this change's archive day when a required
  heading is missing, empty, or marked `n/a:` with no reason. Judging the
  answers is the reviewer's: the `lagrange-reviewer` skill gains a short
  checklist for them.
- **`mix gatehouse.openspec.related "<words>"`** (`verification/FR-1306`) ranks
  open changes and living requirements by term overlap with the words and
  prints the top 10 with their ids. The schema's proposal instruction and the
  `lagrange-lane-protocol` skill tell a drafter to run it first and to extend
  or supersede an open change instead of writing a parallel one. The same
  instruction names `mix gatehouse.brief --codemap`, `--change <id>` and
  `mix gatehouse.graph`.
- **Citations at commit** (`verification/FR-1305`): `mix precommit` runs the
  `citations` check and the presence check when a change's `proposal.md` or
  `design.md` is in the diff.
- **Extensionless citations resolve** (`verification/FR-1018`, modified): a
  backticked `path:line` whose path holds a `/` is resolved with or without
  an extension.

## Non-Goals

- Detecting filler answers by pattern, or a new reviewer agent call in
  `mix gatehouse.openspec.approve`. The reviewer skill judges the answers.
- Back-filling the section into archived changes or into open changes created
  before this change's archive day.
- Semantic search. `related` counts shared terms; it does not embed text.
- Changing the citations rule beyond the extensionless path.
- Editing OpenSpec's own `openspec-propose` skill, which the OpenSpec CLI
  generates; the schema's instruction is what it delivers to a drafter.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1018` (modified: extensionless paths);
  `verification/FR-1304`, `verification/FR-1305` and `verification/FR-1306` (added).

## Metric

- Lines added by the implementation: budget 400, of which `related` at most
  150; read from `git diff --stat` of the landing.
- Drafts turned red at push by `citations`: 3 on 2026-11-17; target 0,
  read from push verdicts.
- Parallel drafts: a new draft whose `related` top 10 holds an open change
  it neither extends, supersedes nor depends on, as the reviewer finds it;
  target 0 per two weeks.

## Impact

- `gatehouse_openspec`: the design template and the proposal instruction
  under `priv/openspec/schemas/lagrange/`, `Gatehouse.OpenSpec.Citations`, a
  `Gatehouse.OpenSpec.ForwardReview` check, `Gatehouse.OpenSpec.Related` with
  `mix gatehouse.openspec.related`, and the `lagrange-reviewer` and
  `lagrange-lane-protocol` skills under `priv/claude_plugin/skills/`.
- ops: `ops/lib/gates.ex` gains one `precommit` step whose paths are
  `openspec/changes/*/{proposal,design}.md`, and the presence check in the
  `openspec.check` list.
