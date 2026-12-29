## ADDED Requirements

### Requirement: `gates/FR-2000` - landings regenerate the Ash sections as a derived commit

The loop lander, `mix gatehouse.hotfix.land` and `mix lagrange.ship` SHALL run
`mix gatehouse.openspec.ash_sync` on the merged tree when a tracked Markdown
file holds an `ash-derived` region, before any check, and commit the Markdown
it rewrote as one commit `specs: regenerate Ash sections`; a tree it leaves
unchanged gets no commit. `mix gatehouse.openspec.ash_sync --check` SHALL
regenerate the sections first on a checkout that is not the base, and judge
them unchanged on the base. A landing SHALL never be refused because its only
finding is stale generated sections.

#### Scenario: stale sections land as a derived commit {#gates/FR-2000/S1}
- **GIVEN** a merged tree whose `contract.md` region is stale
- **WHEN** the landing regenerates the sections twice
- **THEN** one commit `specs: regenerate Ash sections` holds the rewritten file alone, and the second run commits nothing
