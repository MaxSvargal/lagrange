## Decisions

### D1: narrow by later passes

A red that names no branch writes the next landing's size, `ceil(n / 2)` of the `n` lanes it refused nothing of, to `landing-split-REPO`. Halving within the pass was rejected: a landing's deadline is 40 minutes and the steward unit's `TimeoutStartSec` is 45, so the pass could not bound it without a time budget and the same remembered state.

### D2: one include task for both kinds of account

The include moved from `git_insteadof.yml` to `git_insteadof_include.yml`, which takes the accounts in `lagrange_insteadof_into`. `steward.yml` imports it after it makes the account: `git_insteadof.yml` runs before the account exists and before the loops' checkouts, so it cannot take the steward in. A system-scope include was rejected, since it would rewrite the urls of every account of the host.

## Forward review

### Related changes

`land-finished-lanes-and-admit-by-real-memory` (the batch of four) and `land-lanes-by-the-products-own-command` (the landing commands); this change keeps both.

### Options

Two-way door: the size file is removed by hand or by the next landing that says anything of a lane, and the include is one line of the steward's git config.

### Load and time budget

One landing a pass, as before; a batch of four with one culprit takes at most five passes.

### Complexity

One pure function over the outcomes of a landing, linear in at most four lanes.

### Resource bounds

One file of one number for each repository.

### Recursion and re-entry

Passes of the steward do not overlap: the unit is one service.

### Failure and degraded mode

Without the size file a pass lands the full batch. A culprit that lands alone is refused as today.

### Security and tenancy

The include names a file root owns. No tenant data.

### Public interface

None: the report lines keep their forms.

### Observability

`landing-later-REPO` holds the lanes that wait; past an hour the inbox shows `lane_land_later`.

### Second and third step

None planned; a landing command that names the culprit itself makes the narrowing unused.
