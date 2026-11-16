## Decisions

**D1. Split the logs directory from its sibling in the directory task.** The task
loops over `[clone dirname, logs]`. The clone's dirname is not under the share
task's walk, so it keeps 0755 and the account group. The logs directory gets its
own task in `prepush.yml` and in `lane_gate.yml` with
`group` and `mode` chosen by `lagrange_acct_claude | selectattr('user') | list | length > 0`.
Both files set the same logs path, so the two tasks agree and a seat set up by
either file is stable.

**D2. Why not change the share task.** It also fixes files inside the checkout;
excluding `logs` from its find would leave the live host at 2775 by hand. Making
the creators match the share task changes no mode on the live host.

## Risks

A host with pool users that had `logs` at 0755 gets 2775 once, on the first
converge, which is what the share task did a moment later anyway.
