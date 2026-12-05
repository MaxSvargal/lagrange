Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Record the person's decision on `hand-back-a-lane-after-a-trial-merge` SCR-001: if accepted, its owner regenerates `verification/FR-1031/S2` to defer to `verification/FR-1111`; if refused, this change narrows to in-progress changes and says so in its proposal. Verify `openspec validate hand-back-a-lane-after-a-trial-merge --strict`. {no-behavior: a person's decision recorded; no logic}

Task 2.2 of tasks.md.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: SCR-001 of `hand-back-a-lane-after-a-trial-merge` stands as the owner accepted it on 2026-11-09 (this change carries the MODIFIED `verification/FR-1031/S2`), and the `--ids-only` loosening is allowed: the orchestrator may approve a proposed contract whose only difference is the D2 id map. Reason: an ids-only approval changes no promise, and D2's narrow check bounds it; the proposal and design wording is in the patch `lgasks-1203-renumber-approved-ids-through-a-proposed-contract.patch`.

Done: 2026-12-03 orchestrator
