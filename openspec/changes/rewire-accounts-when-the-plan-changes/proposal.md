## Why

`LagrangeGen.Accounts.wire/3` writes the account wiring of a generated
application from its plan: the claim that hands a person who signs in
the rows they wrote as a visitor (`lib/<app>/accounts/claim.ex`, from
the plan's entities with `"follows": "account"`), the role matrix
(`lib/<app>/accounts/roles.ex`, from the plan's operations and the
organization-scoped entities), and the design seeds stripped of scoped
entities. Two of those are written once and never again.

- `new_files/4` passes every new file through `absent/2`, which drops a
  path the application already has. When the plan later moves an entity
  from following its visitor to the account or the organization, the
  claim still names it, and signing in tries to claim rows of a resource
  that no longer has a `visitor_id`. The role matrix keeps the old
  operation list the same way.
- `mix lagrange_gen.gen.plan` applies new entities and operations but
  never runs the account wiring again, so the claim, the roles and the
  seeds go stale on the first plan change after `gen.accounts`.

A person who signs in and loses what they wrote as a visitor, or whose
role suddenly cannot run an operation the plan gives it, feels the
stale wiring directly.

## What Changes

- **The claim and the roles follow the plan (`platform/FR-224`).** The
  generator rewrites `claim.ex` and `roles.ex` from the current plan
  whenever the file is still exactly what the generator wrote for the
  entities or roles it names. A file a person edited is kept, and the
  generator says it kept it.
- **Applying a plan rewires accounts (`platform/FR-225`).** `mix
  lagrange_gen.gen.plan` on an application with accounts applies the
  account wiring again from the applied plan, and its report lists every
  file the wiring changed.

## Non-Goals

- Changing an existing resource's scope. Moving `Task` from visitor to
  organization changes its attributes, its policies and its rows; that
  is the person's change and its migration. This change keeps the
  wiring in step with the plan, not the resource.
- Merging a person's edit with the new plan. An edited claim or matrix is
  kept whole and reported; a three-way merge is a larger tool than two
  small generated modules need.
- The other wired files (`who.ex`, `teams.ex`): they already carry their
  own upgrade by mark (`upgrade/3`).

## Metric

- Plan scope changes after `gen.accounts` that leave the claim or the
  role matrix stale: every one today; target 0 for unedited files.

## Risks and decided questions

- **Q1. How does the generator know a file is unedited?** Decided: by
  regenerating it from the names it currently lists and comparing after
  formatting, the way `generated_client_address?/3` recognises an
  unedited `ClientAddress`. No header, no manifest, nothing extra in the
  application.
- **Q2. Is the kept-edit notice a failure?** Decided: no. It is an
  Igniter notice naming the file and the entities or roles the plan now
  wants, so a person or agent can bring it in step.
- Risk: a formatter version change makes an unedited file compare as
  edited. The file is then kept and reported, which is the safe side.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-224` and `platform/FR-225`.

## Impact

- `packages/lagrange_gen/lib/lagrange_gen/accounts.ex`: `new_files/4`
  treats `claim.ex` and `roles.ex` as regenerable.
- `packages/lagrange_gen/lib/lagrange_gen/accounts/sources.ex` and
  `team_sources.ex`: read back the names a generated file lists.
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.plan.ex`: runs
  `LagrangeGen.Accounts.Igniter.wire/3` when the plan has accounts.

## Consumers

- Axonn: its planner patches plans of generated applications; the
  wiring now follows. No call changes.
- Reelsberry, RESHER: none; neither is a generated application.
