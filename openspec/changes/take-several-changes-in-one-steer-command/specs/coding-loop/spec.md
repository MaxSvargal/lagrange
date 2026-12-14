## ADDED Requirements

### Requirement: `coding-loop/FR-2254` - `hold`, `unhold` and `priority` take several changes in one call and one commit

`mix lagrange.loop hold CHANGE... --reason TEXT [--by orchestrator]` and `mix lagrange.loop unhold CHANGE... [--by orchestrator]` SHALL take one or more changes, and `mix lagrange.loop priority` SHALL take either `CHANGE N|none` or one or more `CHANGE=N|none` pairs. One call SHALL check every change before it writes anything: a change named twice, a change that is not open on the base, a `priority` value that is not a non-negative integer or `none`, and, for `unhold --by orchestrator`, a hold whose `hold_by` is not `orchestrator` (`coding-loop/FR-429`), SHALL each refuse the whole call, exit 1, name every refused change, and leave the base and the working tree as they were. A call that passes the check SHALL make one commit that changes only the named changes' `.openspec.yaml` files, with one `Change:` trailer per change it changes and one `Hold-Set-By:`, `Hold-Lifted-By:` or `Priority-Set-By:` trailer, through the same hooks and landing as one change (`coding-loop/FR-055`, `coding-loop/FR-429`); `priority` SHALL record it as one steer of the `priority` order (`coding-loop/FR-207`). It SHALL print one line per named change. A call naming one change SHALL keep the subject, trailers, output and refusals it has with one change.

#### Scenario: several holds are one commit, and so are their lifts {#coding-loop/FR-2254/S1}
- **GIVEN** open changes A, B and C with no hold
- **WHEN** `hold A B C --reason "worked in a lane" --by orchestrator` runs, then `unhold A B C --by orchestrator`
- **THEN** each makes one commit changing only the three `.openspec.yaml` files, with `Change: A`, `Change: B` and `Change: C` and `Hold-Set-By: orchestrator` or `Hold-Lifted-By: orchestrator`, each prints one line per change, and `hold A --reason one` alone still makes the commit `Hold A`

#### Scenario: one unknown or unliftable change refuses the whole call {#coding-loop/FR-2254/S2}
- **GIVEN** open changes A, B and C
- **WHEN** `hold A NOPE C --reason x` runs, then `hold A B A --reason x`, then, with A held by the person and B by the orchestrator, `unhold B A --by orchestrator`
- **THEN** each exits 1 naming NOPE, A named twice, or A held by the person, makes no commit, and leaves the working tree clean and B held

#### Scenario: several priorities are one commit; one bad value writes none {#coding-loop/FR-2254/S3}
- **GIVEN** open change A with no priority and B with `priority: 4`
- **WHEN** `priority A=1 B=x` runs, then `priority A=1 NOPE=2`, then `priority A=1 B=none`, then `priority A 2`
- **THEN** the first two exit 1 naming `B=x` and NOPE with the base unmoved, the third makes one commit `Set the priority of 2 changes` with `Change: A` and `Change: B`, setting A to 1 and removing B's priority, and prints a line for each, and the fourth makes the commit `Set the priority of A to 2`

### Requirement: `coding-loop/FR-2255` - `claim` and `release` take several changes in one call, all or nothing

`mix lagrange.loop claim [--branch NAME] [--auto] CHANGE...` and `mix lagrange.loop release [--branch NAME] [--force] CHANGE...` SHALL take one or more changes and behave for each as for one (`coding-loop/FR-241`, `coding-loop/FR-391`), printing one line per change. A call naming a change twice SHALL be refused before the remote is read. A `claim` of several changes SHALL read the live claims once and SHALL push no ref when any of them is held by another claimant or conflicts with a live claim by its locks (`coding-loop/FR-403`), the changes of the call not conflicting with one another; it SHALL exit 1 naming every refused change and saying that nothing was claimed. A `release` of several changes without `--force` SHALL drop no claim when any of them is held by another, exit 1 naming each and saying that nothing was dropped. When the remote refuses one ref after the check passed, the others SHALL stay as taken or dropped, and the call SHALL exit 1 naming the refused one. `claim --auto` SHALL report each change as one `--auto` claim does and never exit 1 for a holder.

#### Scenario: several claims and releases in one call {#coding-loop/FR-2255/S1}
- **GIVEN** open changes A, B and C, none claimed, and a loop host's detached clone
- **WHEN** `claim --branch lane/x A B` runs there, then `release --branch lane/x A B C`
- **THEN** the first pushes `refs/claims/A` and `refs/claims/B` and prints a line for each, and the second drops both, printing a line for each and `C is not claimed`

#### Scenario: a change held by another refuses the whole call {#coding-loop/FR-2255/S2}
- **GIVEN** B claimed by `lane/y` on another host and A unclaimed
- **WHEN** `claim --branch lane/x A B` runs, then `claim --branch lane/x A`, then `release --branch lane/x A B`, then `release --force A B`
- **THEN** the first exits 1 naming B's holder and `nothing claimed` and pushes no ref for A; after A is claimed alone, the plain release exits 1 naming B's holder and `nothing dropped` and keeps A's claim; the forced release drops both
