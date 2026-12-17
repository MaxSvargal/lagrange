## ADDED Requirements

### Requirement: `landing/FR-004` - the hotfix route reads a product's own gates module

`mix gatehouse.hotfix.land` SHALL put the project's own compile path on the
code path before its rehearse step reads the gate steps, so a product whose
`.gatehouse.exs` names its own `gates:` module (built by the compile step in a
child process) gets that module's `loop.rehearsal` verdict instead of an
`UndefinedFunctionError`.

#### Scenario: a product with its own gates module {#landing/FR-004/S1}
- **GIVEN** a product whose `.gatehouse.exs` says `gates: ProductGates`, whose compile step left `ProductGates` on its compile path only, and whose `loop.rehearsal` step rejects the tree
- **WHEN** `mix gatehouse.hotfix.land --skip-tests --dry-run` runs on a hotfix branch
- **THEN** the rehearse step runs `mix lagrange.loop rehearse --stale` and the landing goes on to the fast-forward check

### Requirement: `landing/FR-005` - a landing takes the union of append-only conflicts

`mix lagrange.ship` and `mix gatehouse.hotfix.land` SHALL resolve a merge
conflict whose every hunk only appends lines after the base's lines on each
side, the base's last line perhaps gaining a trailing comma: the result SHALL
be the base, then main's (for the hotfix route, the hotfix's) added lines, then
the other side's, the earlier side's last added line gaining the comma when the
base's last line gained one, committed as the merge. Any other conflict, a file
added on both sides or a file either side removed SHALL still refuse the
landing, naming each file left conflicted.

#### Scenario: two items appended after one list item {#landing/FR-005/S1}
- **GIVEN** `config/config.exs` with `ash_domains: [Resher.Accounts, Resher.Catalog]`, one item per line, and two branches that each append one domain after `Resher.Catalog`, adding its comma
- **WHEN** the second branch lands after the first
- **THEN** the file lists `Resher.Catalog,`, the first branch's domain with a comma and the second's, and the landing goes on

#### Scenario: a conflict that changes a line {#landing/FR-005/S2}
- **GIVEN** one branch renames `Resher.Catalog` and the other appends a domain after it
- **WHEN** the second lands
- **THEN** the landing refuses naming `config/config.exs`, and the merge is aborted

### Requirement: `landing/FR-006` - a landing takes the union of gettext entries

The same landings SHALL resolve a conflict in a `.po` or `.pot` catalog by the
`po` merge by entry (`coding-loop/FR-2690`) when it leaves no entry marked, and
refuse naming the file otherwise.

#### Scenario: entries both sides added {#landing/FR-006/S1}
- **GIVEN** `priv/gettext/default.pot` and two branches that each add a different `msgid` at its end
- **WHEN** the second lands
- **THEN** the catalog holds both entries and the landing goes on

### Requirement: `landing/FR-007` - a landed lane gives back its disk

After a lane or loop run's branch is fully on the base (its head an ancestor of
`origin/main`), the platform SHALL remove its worktree and the per-user build
copies under it (`_build/as-*`), and SHALL leave every worktree whose branch
holds a commit the base lacks, or that holds uncommitted work.

#### Scenario: a landed and an unlanded worktree {#landing/FR-007/S1}
- **GIVEN** two lane worktrees, each with a `_build/as-USER` copy whose files only the account USER may delete, one whose head the base holds and one with a commit the base lacks
- **WHEN** the prune runs on both
- **THEN** the landed one and its build copy are gone, removed as USER through `lagrange-as`, and the other is untouched
