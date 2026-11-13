## Context

See proposal.md, Why.

## Decisions

### D1. The role reads the live count

`loop_roles.yml` runs `postgresql_query` on `pg_stat_activity` for the
loop database (always, also in check mode, `changed_when: false`), and
sets `limit = max(lagrange_loop_db_conn_limit, live + lagrange_loop_db_reserve)`.
The reserve is the variable the budget already reads, so there is one
figure for headroom. A database that does not exist yet has 0 live
sessions.

### D2. The notice

When the limit is above the computed one, the converge prints one
`notice:` line with the live count, the limit set and the computed
figure, and that the limit drops on a later converge once old
sessions end. The drop needs no step: the next converge computes the
limit again.

### D3. The budget

`LoopConnections.transition_limit/3` is `max(computed, live + reserve)`;
`budget/2` takes the open sessions (0 at load) and uses it for the
loop database's share. A role test asserts the rendered limit equals
`budget/2`'s for the same rows.

## Reuse record

- The role test reuses the stub `community.postgresql` modules of
  `loop_host_roles_test.exs`, with a stub `postgresql_query`.

## Risks

- A limit above the computed one lets the loop take connections the
  gates' databases need until the old sessions end. That is the cost
  of not locking out the loop; the notice names it.

## Notes

- Decision: the headroom stays `lagrange_loop_db_reserve` (20); no separate variable.
- `deployment/FR-380` and `deployment/FR-381` were reserved by repeated `id_next` runs while this change was written and are unused. They stay reserved for future use.
