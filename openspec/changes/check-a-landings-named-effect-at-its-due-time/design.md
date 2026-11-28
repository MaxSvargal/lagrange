## Context

The orchestrator's practice (skill section "Delivery and effect"): name the expected number at queue time, check it about 2 h after landing, and on a miss trace the delivery chain before adding another knob. The 24 check and measure rows of the input plan file are that practice by hand. The repository already has the metric's name (`verification/FR-1380`) and some figures (`verification/FR-1378`); this change adds the expected value, the due time and the check.

## Decisions

- **D1. The effect lives in the change.** It is the change's claim, so it sits in `.openspec.yaml` next to `metric:`, written by the draft's author and kept through approval. A person edits it only through the change.
- **D2. Three sources, all read-only.** `vitals:` and `land_log:` read what the platform records; `command:` runs a command the host profile names (for example a 178 memory pressure read), never a free shell string from the change.
- **D3. Due after the landing, not after a converge.** Most rows waited on a landing; a change whose effect needs a converge names `after:` long enough, and a pin lag is named by `deployment/FR-1601`.
- **D4. One row, one item.** The `effect` row is the record; an item opens only for `missed` or `unmeasured`, so a met effect costs no attention.

## Evidence

- plan-items.tsv rows (input): `pgweightcheck` ("measure rstrain43+ for Postgres BEGIN timeouts after the 19:03Z weight; none = keep"), `p1127-gatecheck` ("exit=75 in trainq events since 19:40Z: 0 (was 4)"), `p1127-rsmem2peak` ("resher precommit peak under 5 GB, swap under 1 GB"), `lgtraindetach`, `pindriftcheck`, `load64b`.
- `packages/lagrange_loop/lib/lagrange/loop/after_landing.ex:3`: commands after a base move, judged only by their exit.

## Risks / Trade-offs

- [A figure that moves for other reasons] -> the item names the expected and read values; deciding the cause stays with the orchestrator.
- [Sources not yet built] -> `unmeasured` names the missing source, which is itself the finding.

## Open questions

- Should a `missed` effect also hold the next change with the same metric (recommended: no, a hold needs a person's or the orchestrator's reason)?
