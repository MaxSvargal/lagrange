## Why

What a blast radius demands is decided in six places, and each one
writes `critical` itself (rules review F3, design.md, Grounding):

- `Lagrange.Loop.Preflight` (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:115-124`) decides whether a
  critical change is mutation-tested by matching the text
  `"gatehouse.mutate"` inside the commands of `loop: [finish:
  [critical:]]`. A wrapper script that runs mutation passes nothing; a
  comment holding the words passes everything.
- `Lagrange.Loop.Finish.commands/3` runs `config[:finish][radius]` as
  `sh -c` strings, so a step's name is copied as a shell command into
  each product: Lagrange's `./.gatehouse.exs:181` and RESHER's
  `.gatehouse.exs` line 20 hold the same `finish: [critical: ["mix
  gatehouse.mutate"]]`, while `openspec: [mutate:]` already names that
  command (`open_spec.ex:33`).
- Who approves a critical change is hard-coded twice:
  `Gatehouse.OpenSpec.Escalation` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex:55-57`) and the
  steward's deny (`steward/deny.ex:90-91`). Who accepts a finished one
  is hard-coded a third time in `Lagrange.Loop.Watch` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:646-664`,
  `:1178-1196`).
- Reviewer model separation is checked for every radius by
  `Lagrange.Loop.Config` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:536-544`), with the radii listed
  again in `packages/lagrange_loop/lib/lagrange/loop/config.ex:46`.
- The principles state the policy in prose
  (`principles.md:168-216`: critical means review, mutation and person
  acceptance) and nothing ties the prose to these six readers.

## What Changes

- **One policy declaration (`coding-loop/FR-538`).**
  `Gatehouse.OpenSpec.Radius` returns, per radius, the finish step ids,
  the review separation, the approver and the acceptor, from `openspec:
  [radius: [...]]` over defaults: `critical` finishes with `:mutate`,
  needs the person to approve and to accept; `contained` and `coupled`
  finish with no step, are approved by the orchestrator and accepted by
  the runner; every radius reviews on another model. A critical
  approver or acceptor weaker than the person, or an unknown step id, is
  refused at load. The policy adds its rules to the registry of
  `declare-every-rule-in-one-registry`.
- **Finish steps by id (`coding-loop/FR-539`).** The runner runs each
  finish step id of the change's radius: `:mutate` resolves to the
  `openspec: [mutate:]` command, any other id to `mix gatehouse.step
  <id>` of `rebuild-the-gates-on-one-check-kernel`. Preflight refuses a
  radius whose step resolves to nothing, naming the radius, the policy
  key and the step id; it no longer reads command text.
- **Approval, acceptance and review read the policy
  (`coding-loop/FR-540`).** `Escalation`, the steward's deny, the
  watch's person inbox item and `Config`'s reviewer separation read
  `Gatehouse.OpenSpec.Radius`; a `radius_literals` check fails on a
  decision that compares a radius to a literal anywhere else.

Deleted: the `=~ "gatehouse.mutate"` test of `Preflight.mutants/1`, the
`finish: [critical: []]` default merged in `Lagrange.Loop.Config`, the
`critical` literals of `Escalation.critical/1`, `Deny` and
`Watch.critical/2`, and Lagrange's `finish: [critical: [...]]` line in
`.gatehouse.exs`. A `loop: [finish: [<radius>:]]` key is refused, naming
its new place; `loop: [finish: [shape:]]` stays.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-538` to `coding-loop/FR-540`.

## Non-Goals

- Which radius a change has. `blast_radius:` in `.openspec.yaml` and its
  values are unchanged.
- The mutation tool and its score (`mix gatehouse.mutate`). This change
  only resolves the step that runs it.
- The check kernel's step ids and derived commands. They are
  `rebuild-the-gates-on-one-check-kernel`'s.
- The reviewer's prompt and verdicts (`coding-loop/FR-019`).
- A per-radius model choice. `loop: [models:]` keeps it
  (`coding-loop/FR-022`); this change only says which radii require
  separation.

## Impact

- `packages/gatehouse_openspec`, the app `gatehouse_openspec`: new
  `Gatehouse.OpenSpec.Radius`, the `radius:` key of the `openspec:`
  section, `Escalation` reading it, the `radius_literals` check in
  `Gatehouse.OpenSpec.checks/0`, the policy's rules for the registry.
- `packages/lagrange_loop`, the app `lagrange_loop`: `Preflight`,
  `Finish`, `Runner`, `Steward.Deny`, `Watch` and `Config` read the
  policy; `Config` refuses the radius keys of `loop: [finish:]`.
- Lagrange's `.gatehouse.exs` loses its `finish: [critical:]` line.
- No resource, attribute or migration.

## Consumers

- `.gatehouse.exs` (this repository) holds
  `loop: [finish: [critical: ["mix gatehouse.mutate"]]]` at line 176;
  this change deletes it, since the default finishes critical with
  `:mutate`.
- RESHER: its `.gatehouse.exs` holds
  `finish: [critical: ["mix gatehouse.mutate"]]` at line 20; it deletes
  the line on the bump that brings this change, since the default
  already finishes critical with `:mutate`. Until it does, its config
  load is refused naming `openspec: [radius: [critical: [finish:]]]`.
- axonn, Reelsberry: get the same defaults with no line of their own.

Cost: one module of about 150 lines, one settings key, one check; six
readers lose their literals.
Escape hatch: a product adds steps to a radius (`openspec: [radius:
[coupled: [finish: [:mutate]]]]`) or raises a radius's approver to the
person; it cannot lower `critical`'s.

## Depends on

`rebuild-the-gates-on-one-check-kernel`: a step id resolves to `mix
gatehouse.step <id>`, and step ids are its registry's.
`declare-every-rule-in-one-registry`: the policy's rules and their
points are entries of its registry, and the preflight refusals carry
its ids.

This change supersedes the per-radius command lists that
`coding-loop/FR-020` and the `finish: [critical:]` clause and S3 that
`coding-loop/FR-021` state in the open change
`review-and-land-a-finished-change`; that change's text is amended there
(design.md, Migration Plan).
