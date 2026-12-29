## Context

See proposal.md, Why.

## Evidence

- `converge()` in `lagrange-self-converge` compared a literal list, and `Delivery` carried a copy of it with a comment that names the helper.
- `tasks/checkouts.yml` installs the gate scripts with `ansible.builtin.copy`, which writes a temporary file and renames it. A bash process reads its script from the open file, so it keeps the old one.

## Decisions

- **D1. The tags are one inventory value**, passed to the unit as `LAGRANGE_SELF_CONVERGE_TAGS`. No second unit and no second helper.
- **D2. The list is a file beside the roles.** The helper reads it from the landed commit, so a landing that adds a path is judged by its own list. Bash and Elixir both read a file of lines.
- **D3. A commit without the list is refused**, not treated as "nothing differs", which would move the source record past a change nobody played.
- **D4. The unit is still installed by one operator converge** with the tag `loop_host`: `self_converge.yml` and `mirrors.yml` do not carry `lane_gate`.

## Risks / Trade-offs

- A running gate starts `lagrange-seat-fetch`, `lagrange-mix-seat` and `lagrange-killshield` by path later on, so it can meet the new text of a helper. Their arguments change rarely, and a landing that changes one must take the old form for one run.
- Whatever lands on the main of that mirror runs as root on the check host. This is the rule loop hosts already follow.

## Forward review

### Related changes

- `judge-a-gate-stamp-by-the-roles-it-was-written-from` (`coding-loop/FR-12415`): added the comparison; this change gives it the shared list.

### Options

Two-way door: the change can be taken back by one commit. A separate unit for check hosts would be a copy of the same steps. Installing the scripts in the hook would need root there.

### Load and time budget

One play with the tag `lane_gate` per landing that changes a named path, none otherwise.

### Complexity

One setting and one file; one copied list goes away.

### Resource bounds

The unit's `TimeoutStartSec` stays. Requests during a play cost one more run, at the newest commit.

### Recursion and re-entry

The play does not replace the kit it runs from, and the hook writes a request only on a push.

### Failure and degraded mode

A failed play is a red `converge` row and a failed unit; the next landing starts from the same commit. Without the list in the checkout the stamp check reports every old stamp.

### Security and tenancy

The unit, its values and the tags are owned by root. The request directory holds one sha, checked against the mirror.

### Public interface

`lagrange_loop_self_converge_tags` in the host inventory.

### Observability

The `converge` verdict row and the finding `delivery:stamp:HOST`.

### Second and third step

A check host that names a second mirror needs a list of mirrors; nobody asked for it.
