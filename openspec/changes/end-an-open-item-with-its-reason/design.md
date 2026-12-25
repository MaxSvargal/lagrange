## Decisions

- **The rule lives in `Inbox.clear/1`**, the health pass's one update that closes items whose condition is over. It gains the loops, events and newer items of the item's change as reasons to close; no new pass, table or migration.
- **The key names the change.** `claim_lapsed:CHANGE`, `run_ended:CHANGE` and `handback:CHANGE` make a repeat count on the open item (`coding-loop/FR-10300`), whose text follows the newest cause. Items under the old keys fold by the same update.
- **Liveness is read, not written.** `Reap.answering/1` finds the ended loops whose `answered` process lives; status, triage, the slot wait and the garbage collection read it. The row keeps its outcome, so no second writer races the runner's own end.
- **One helper repairs a bare checkout**, run as root by the role and by the collector: only root sees every process's open files, and each write runs as the account.
- **`GIT_DIR` is dropped in `lagrange-mix`**, which every mix command of a loop host passes, not at each caller. `GIT_INDEX_FILE` stays: it is the tree a commit hook judges.
- **The setup uses the shim's own bypass**, `LAGRANGE_MIX_RUN=local:PID`, which a live run of the shim hands its nested commands. A second switch would be a second admission rule.

## Coordination

`keep-the-git-environment-out-of-tests` (`deployment/FR-2625`) made the repair this change completes; its scenarios hold unchanged. `coding-loop/FR-344`, `coding-loop/FR-10012` and `coding-loop/FR-10303` live in open approved changes, so their wording is SCR-001.

## Forward review

### Related changes

`carry-the-signal-in-the-orchestrator-inbox` counts repeats and expires state items; `keep-the-inbox-to-decisions` folds asks; `refuse-to-restart-work-a-landed-or-handed-back-branch-holds` lists hand-backs.

### Options

Two-way door: each requirement reverts alone. A shorter expiry (rejected: it closes items whose reason still holds). Closing at each writer that starts, lands or archives a change (rejected: about ten writers, and a missed one leaves the item). A `--now` switch of the shim for the setup (rejected: a second bypass).

### Load and time budget

One bulk update per health pass, as before, with three `exists` over the item's repository and change; one bounded update per watch tick for the claims. The setup's limit is 540 seconds per checkout. A run here has the lowest CPU priority, so on a saturated host it may end at the limit; the converge then goes on and names the step.

### Complexity

Two small scripts replace two inline ones; no process, table, migration or timer.

### Resource bounds

The update touches open items only. The scan of open files runs only for a bare checkout with a stale lock. The setup adds at most one run beside the admitted ones, as a nested command does.

### Recursion and re-entry

A closed item opens again when its cause happens again. A mix command the setup's run starts is nested in the same way.

### Failure and degraded mode

An unreadable slice shows its peak and limit as unknown. A lock that is fresh or held stays and is named, and the next health pass tries again. A setup that fails leaves no stamp, so the next converge runs it again.

### Security and tenancy

The root helper reads the checkout and writes only through `runuser` as its account, so a link in the checkout reaches nothing the account could not.

### Public interface

The item keys `claim_lapsed:CHANGE`, `run_ended:CHANGE`, `handback:CHANGE` and `oom_killed:SLICE:TIME`; the role variable `lagrange_loop_setup_limit_s`.

### Observability

`closed_as` `cleared` marks the closed items; the converge prints a checkout's repair and a setup's failed step.

### Second and third step

Count open items per kind after a day; a kind that still grows has a cause with no end rule.
