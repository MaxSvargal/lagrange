# SCR-001: the delta's three Evidence: lines carry no link, so the archive reds the evidence check

Status: accepted

Recommended: drop the `Evidence: ` prefix from the three lines in `specs/hosting/spec.md` (lines 7, 28 and 44) and keep each sentence as plain rationale; then archive.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: finish gate red after archive
Criterion: `sandbox/FR-321`, `sandbox/FR-322`, `sandbox/FR-323`
Iterations affected: the loop's finish gate (parked "the finish gate failed: "), lane/lgfinishred-1129
Cost to date on this criterion: $0.00

## Current text

> Evidence: Axonn production deployment `01a1f330`, 2026-11-19, rolled back in its build phase with `sandbox_unavailable no_capacity`.

> Evidence: Axonn production, 2026-11-19. A capture asked for its cap of 3072 MB on a gateway with 185 MB free, and waited 15 minutes.

> Evidence: Axonn production, 2026-11-19 10:37 UTC. 33 records were `starting`, each with a scheduled `AwaitCapacity` job and no placement: ...

## Why the loop cannot satisfy it

MEASURED 2026-11-29 on lane/lgfinishred-1129-2 (`openspec archive take-the-waits-off-the-build-path --yes` on main 45c94a4bb, then `mix openspec.check`): `evidence` fails with "openspec/specs/hosting/spec.md:540, :561, :577: an Evidence: line with no link, or a link that does not resolve". `Gatehouse.OpenSpec.Evidence` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/evidence.ex:27`) reads every living-spec line that starts with `Evidence: ` as a pointer that must hold a resolving link. The check reads living specs only, so the lines pass while they sit in the change and fail once the archive promotes them. The text is approved, so an agent may not edit it.

## Options

1. Drop the `Evidence: ` prefix and keep the sentences (recommended: no link to keep alive, the text is unchanged).
2. Keep the prefix and add a link to the archived design, `[design](../../changes/archive/DATE-take-the-waits-off-the-build-path/design.md)`; the date is known only at archive time.
3. Move the three sentences into `design.md`, Evidence, and drop them from the delta.

## Follow-up

`Gatehouse.OpenSpec.ArchiveReady.reasons/2` let this change reach the finish gate; it could run the evidence rule on the promoted text before an archive.

## Decision

By: Lagrange dev2 (person, standing permission 13)
Date: 2026-11-29
Rationale: option 1; the sentences stay as plain rationale, no link to keep alive, and the archive passes the evidence rule.
