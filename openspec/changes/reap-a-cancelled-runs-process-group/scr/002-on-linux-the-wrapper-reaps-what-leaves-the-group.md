# SCR-002: on Linux the wrapper also reaps a descendant that leaves the group

Status: accepted

Recommended: accept; the delta states what task 3.3 built, keeps S2's title so the archive can replace the requirement, and drops `skip_specs`.

<!-- Written by the integration's openspec.check fix on 2026-12-03. -->

## Trigger

Signature: delta wider than its SCR
Criterion: `model-access/015-FR-011`, `model-access/015-FR-011/S2`,
`model-access/015-FR-011/S3`; `openspec validate` refuses the change: the
MODIFIED block omits the scenario titled "descendant leakage on macOS is
asserted, not assumed away", and `skip_specs` is set beside a delta
Iterations affected: 1 (tasks 3.2 and 3.3)
Cost to date on this criterion: $0.00

## Current text

SCR-001's replacement (accepted by the person on 2026-11-08) says a
descendant that leaves the group survives on every host without a cgroup,
and retitles S2 "a descendant outside the group is asserted, not assumed
away".

## Why the loop cannot satisfy it

Task 3.3 made the wrapper a child subreaper on Linux
(`PR_SET_CHILD_SUBREAPER`), so there a `setsid` descendant is reaped too.
The delta says so in its requirement text and adds S3; S2 now holds for a
host with neither a cgroup nor a subreaper. SCR-001 named the Linux
subreaper as a rejected alternative "for now", and no SCR recorded taking
it up. `openspec validate` matches a MODIFIED scenario by its title, so the
retitled S2 reads as a dropped scenario.

## Fault layer

Spec

## Proposed replacement

The delta as it stands, with two edits: S2 keeps its current title,
"descendant leakage on macOS is asserted, not assumed away", over the body
SCR-001 gave it; and `.openspec.yaml` drops `skip_specs: true`.

## Behavior change?

**YES**

On Linux without a cgroup, cancelling a run now also ends a descendant that
called `setsid`, where SCR-001 recorded it as surviving. Nothing that
relied on such a descendant outliving its run is known.

## Blast radius

contained
Capabilities affected: model-access

## Downstream regeneration required

- [x] specs/model-access/spec.md: S2's title
- [x] .openspec.yaml: `skip_specs` removed
- [ ] the S3 test run on the Linux check host

## Alternatives considered

- Revert task 3.3 and keep SCR-001's text. Rejected: a narrowed launch's
  `setsid` helper would outlive every cancelled run on the loop host.

## Decision

By: orchestrator (standing permissions item 12, contained)
Date: 2026-12-03
Rationale: the code reaps more than SCR-001 promised and only on Linux; the text now says so.
