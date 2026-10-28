## Decisions

- **Prepush, not precommit.** Advisories arrive without a code change, and
  a network call does not belong in the 5-second commit gate.
- **Accepted list in the repo.** A reviewer sees every accepted advisory
  and its reason.

## Reuse record

- `mix hex.audit`, `mix_audit`, `sbom`, the gatehouse step and report
  shapes.

## Enforcement

Tests keyed `testing/FR-297/S1`, `S2` with a stubbed audit output.

## Risks / Trade-offs

- **The advisory feed is offline.** Mitigation: the step reports, and does
  not fail, when the feed cannot be fetched.
