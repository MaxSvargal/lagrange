## Why

`list-the-persons-decisions-from-the-repository` derives the person's
open items from the checkout it runs in. Three gaps keep the
orchestrator assembling the person's queue by hand, one lane at a time:

- **Person-only actions live in four places with four markers.** On
  2026-11-06, Lagrange's `main` holds patches at a change's top
  (`keep-people-on-the-specs-and-agents-on-the-code/principle-x.patch`,
  `principle-x-roles.patch`) and under `patches/` (three changes), lanes
  add three more under `patches/`, and RESHER keeps its four under
  `scr/NNN-*.patch` beside the SCR they apply. Tasks mark the person's
  part with `(attended`, `{person:`, `{operator:` or a `Needs-person:`
  line under a ticked task. `Gatehouse.OpenSpec.PersonQueue` reads only
  unticked tasks, so the two `Needs-person:` lines on `lane/land-all`
  (`check-the-agent-docs-links` 4.1, `hand-back-a-lane-after-a-trial-merge`
  4.1) never reach the queue.
- **The queue sees one checkout.** About 30 lanes were unlanded on
  2026-11-06. An SCR written or answered on a lane, or a patch a lane
  adds, is invisible to `mix gatehouse.openspec.person` on `main` until
  the lane lands, and an answer given on one lane is asked again from
  another.
- **An item says nothing about its risk.** An item carries a
  recommendation when its anchor states one, but no blast radius, so the
  orchestrator cannot batch the contained answers into one question and
  hold the critical ones apart.

SCRs answer with words nobody agreed on. Of the 21 SCRs on `main`, nine
say `Status: decided`, one says `Status: accepted by the orchestrator as
reviewer, 2026-11-05. Applied to`, and eleven have no status line;
`lane/scr-decisions` adds `Status: accepted`. RESHER writes the status line in
Russian, with the owner and a day-first date. The person queue closes an SCR on any
of six words, and nothing checks the decision's form, so who decided,
when and why is free prose or missing.

## What Changes

- **One place, one manifest (`verification/FR-1118`).** A person-only
  action of a change is a file under `openspec/changes/<change>/person/`:
  a patch, or a Markdown action. Its leading lines are its manifest:
  `Recommended:`, `Blast-radius:`, and for an action `Command:`, with
  optional `Covers:` and `Due:`. A task waiting on the person carries
  one marker, `{person: person/<file>}`. `mix openspec.check` reports a
  person file elsewhere, a manifest without its fields and a legacy
  marker.
- **One command across the branches (`verification/FR-1119`).** `mix
  gatehouse.needs_person` lists every pending item on the base and on
  each unlanded lane branch, reading the branches' trees without a
  checkout. An item is listed once, with the branches where it is open,
  and an answer given on a lane that has not landed is shown as such.
- **Every item carries its answer and its risk (`verification/FR-1120`).**
  Each item gains `blast_radius` and `branches`. `--question` prints the
  whole queue as one message the orchestrator can send: numbered items,
  critical first, each with its recommended answer.
- **One SCR vocabulary (`verification/FR-1121`).** `Status: proposed |
  accepted | rejected | superseded`, and every other value is a finding.
  A non-proposed SCR holds a `## Decision` section with `By:`, `Date:`
  and `Rationale:` lines, plus `Superseded-by:` when superseded. A
  product maps its own words onto the four.
- **The old values migrate (`verification/FR-1122`).** `mix
  gatehouse.needs_person --migrate` rewrites old SCR statuses, moves
  person files into `person/` and rewrites legacy task markers, printing
  each edit; a second run changes nothing.

## Non-Goals

- Applying an answer for the person. The queue prints commands; who runs
  them stays as `list-the-persons-decisions-from-the-repository` and the
  approve task decide.
- Changing which drafts the orchestrator may approve
  (`Gatehouse.OpenSpec.Escalation`).
- Reading uncommitted work in other worktrees. A lane's item appears
  once it is committed on its branch.
- Translating RESHER's SCRs. Its words map onto the vocabulary through
  its own settings.

## Metric

- Person items an orchestrator assembled by hand per wave: every item
  on 2026-11-06; target 0, as one command lists them all.
- SCRs on `main` with a status outside the vocabulary or no decision
  record: 21 of 21 on 2026-11-06 (none says `proposed`); target 0 after
  the migration.
- Person files outside `person/`: 5 on `main`, 3 more on lanes, 4 in
  RESHER; target 0.

## Risks and open questions

- **Q1. `person/` or `patches/`?** Six of Lagrange's eight patches, on
  `main` and the lanes, are already under `patches/`. Recommended: `person/`, because the folder
  also holds actions that are not patches (sign in a CLI, rotate a key)
  and its name says who acts; the migration moves all eight, each in
  the commit that lands its branch.
- **Q2. Does an SCR stay under `scr/`?** Recommended: yes. An SCR is a
  request about approved text with its own template; the queue lists it
  as an `scr` item. Only the patch that applies an accepted SCR moves to
  `person/`, and the SCR names it on a `Patch:` line.
- **Q3. What does `decided` become?** Every `decided` SCR on `main` has
  a `Decision:` line saying `accepted`, `option A`, `both A and B` or
  `D2 confirmed`. Recommended: `accepted`, keeping the line as the
  rationale; a `Decision:` line that starts with `rejected` becomes
  `rejected`.
- **Q4. Are lane items reliable?** A lane may be stale or abandoned.
  Recommended: list them with the branch and its age, and let
  `keep-main-clean-at-each-landing` turn an abandoned lane into one
  `stale-lane` item instead of many.
- Risk: reading 30 branch trees per call is slow. Mitigation: the
  reader caches per tree hash under the common git directory, so an
  unchanged branch costs one `rev-parse`.
- Risk: RESHER's SCRs carry no `Blast radius` section today. Mitigation:
  the item takes its change's `blast_radius:`, and the check reports
  the missing section as advisory in a product until it migrates.
- Risk: lane-only changes this one follows (`land-every-lane-through-one-queue`,
  `see-the-unlanded-lanes`) cannot be named in `depends_on` until they
  land; the design names them, and the dependency is added at the trial
  merge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1118` to `verification/FR-1122`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.PersonQueue`
  (manifest fields, `blast_radius`, `branches`, the question), a new
  `Gatehouse.OpenSpec.PersonFiles` check and `Gatehouse.OpenSpec.ScrStatus`
  check in `mix openspec.check`, `mix gatehouse.needs_person` (the old
  `mix gatehouse.openspec.person` stays as a deprecated alias), and the
  SCR template `priv/openspec/templates/scr.md`.
- `packages/gatehouse`: a tree reader over a branch, shared with the
  drift report of `see-the-unlanded-lanes` when it lands.
- `openspec/changes/*/scr/*.md` and person files on `main`: rewritten
  once by the migration.
- Skills: the orchestrator's `references/questions.md` asks from
  `--question`.
