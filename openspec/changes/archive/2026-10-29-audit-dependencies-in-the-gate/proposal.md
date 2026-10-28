## Why

No gate in Lagrange, axonn or Reelsberry checks dependency advisories or
retired packages. The only check is the Elixir plugin's commit hook on one
developer's machine, which runs `mix hex.audit` and refuses the commit. It
is not in the repos, so another machine or an agent outside Claude Code
never runs it. axonn checks npm advisories for its sandbox templates
(`sandbox.prewarm_audit`); nothing checks the Mix lock. The owner accepts
four `hackney` advisories and clears the rest with in-range bumps, but that
list lives in a memory note, not in a file a gate reads.

Depends on: none.

## What Changes

- A gatehouse step `deps.audit` runs `mix hex.audit` for retired packages
  and `mix deps.audit` (`mix_audit`) for advisories.
- It fails on any advisory or retired package not listed in
  `deps.accepted`, a committed file of advisory ids, each with a reason.
- An accepted row whose advisory no longer applies is reported as stale.
- It runs in `prepush`, since advisories change without a diff.
- `mix release` writes a CycloneDX SBOM beside the tarball
  (`mix sbom.cyclonedx`).

## Non-Goals

- Automatic bumps. The step names the in-range bump when one exists.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-297`, dependency advisories are gated against
  a committed accepted list.

## Impact

One gatehouse step, `mix_audit` and `sbom` as dev dependencies, and a release
step in the kernel's release helper.

## Consumers

- axonn: `deps.accepted` holds the four `hackney` advisories
  (`audit-dependencies-in-the-gate`).
- Reelsberry: an empty `deps.accepted`.

Cost: one step, two dev deps. Escape hatch: a row in `deps.accepted`,
seen in review.
