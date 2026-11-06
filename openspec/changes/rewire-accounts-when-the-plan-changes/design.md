## Context

- `LagrangeGen.Accounts.new_files/4` builds the claim from
  `followers/1` (entities with `"follows" => "account"`) and, with
  organizations, the role matrix from `roles/1` and `scoped/1`, then
  drops every path the application has through `absent/2`.
- `without_scoped_seeds/3` and `gated/4` already run on every wire;
  `upgrade/3` replaces `teams.ex` and `who.ex` when a mark is missing.
- `Mix.Tasks.LagrangeGen.Gen.Plan` applies entities and operations and
  one codegen; it does not compose `lagrange_gen.gen.accounts`.
- `LagrangeGen.Accounts.Igniter.wire/3` applies `Accounts.wire/3` to an
  existing tree through Igniter, which lists the files it changed.

## Decisions

### D1. Regenerable by recognition

`claim.ex` and `roles.ex` leave `absent/2` and go through one function,
`regenerated(files, path, source_for)`: it reads the names the current
file lists (the claimed resources from its `@resources` list, the
matrix from its `@matrix` and `@scoped` attributes), renders
`source_for.(names)`, and compares both after `Code.format_string!/1`.
Equal means unedited: the file is replaced with `source_for.(plan
names)`. Unequal means edited: the file stays, and the wire returns a
notice naming the path and the plan's names. A file that does not parse
is edited.

### D2. gen.plan composes the account wiring

After its entities and operations, `gen.plan` calls
`LagrangeGen.Accounts.Igniter.wire(igniter, [])` when
`LagrangeGen.Plan.accounts?/1` holds for the applied plan. Applying the
wiring twice changes nothing (the module's documented property), so a
plan with no scope change adds no diff.

## Reuse record

- `LagrangeGen.Accounts.generated_client_address?/3` and
  `fingerprint/1`: the recognise-by-regeneration pattern D1 follows.
- `LagrangeGen.Accounts.Igniter.wire/3` and `rewrite/2`: D2 calls them.
- `LagrangeGen.Accounts.Sources.claim/1`,
  `LagrangeGen.Accounts.TeamSources.roles/2`: the renderers, unchanged.
- Considered and not used: a generated-file manifest under `.lagrange/`.
  It would be a second record of what the files already say.

## Enforcement

- `platform/FR-224`: `packages/lagrange_gen/test/lagrange_gen/accounts_test.exs`,
  over `LagrangeGen.Accounts.wire/3` on in-memory file maps.
- `platform/FR-225`:
  `packages/lagrange_gen/test/lagrange_gen/plan_accounts_test.exs`,
  over `Igniter.Test` with a generated application's files.

## Risks / Trade-offs

- [An edited file goes stale] by choice; the notice names what the plan
  wants.

## Migration Plan

D1, then D2. An application generated before this change has unedited
files that D1 recognises, so its next wire brings them in step.

## Open Questions

None.
