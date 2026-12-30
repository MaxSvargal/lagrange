## Decisions

### D1: narrow by later passes

A red that names no branch writes the next landing's size, `ceil(n / 2)` of the `n` lanes it refused nothing of, to `landing-split-REPO`. Halving within the pass was rejected: a landing's deadline is 40 minutes and the steward unit's `TimeoutStartSec` is 45, so the pass could not bound it without a time budget and the same remembered state.

### D2: one include task for both kinds of account

The include moved from `git_insteadof.yml` to `git_insteadof_include.yml`, which takes the accounts in `lagrange_insteadof_into`. `steward.yml` imports it after it makes the account: `git_insteadof.yml` runs before the account exists and before the loops' checkouts, so it cannot take the steward in. A system-scope include was rejected, since it would rewrite the urls of every account of the host.
