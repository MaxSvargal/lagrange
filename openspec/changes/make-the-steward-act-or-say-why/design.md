## Context

`Lagrange.Loop.Steward.run/1` (`coding-loop/FR-620`) runs one pass per
repository the policy names. Each pass reads the policy, matches its
entries to the stream rows of its repository, and for each match checks
the hold, the caps, the thrash rule, the deny list and the author before it
calls a verb of the actions module, with a start and a result row in the
decision log (`Lagrange.Loop.Steward.Audit`). An `answer` entry with
`options:` calls `choose/3` first; on the host that verb returns
`{:error, "no model runner for the steward on this host"}`. A failed action
counts a try per trigger; three tries with no new row of the trigger's
subject escalate and stop that trigger (`coding-loop/FR-367`).

## Evidence

- MEASURED 2026-11-28 09:30Z on dev1 (130), read only, from
  `/var/lib/lagrange/steward/decisions.tsv`: 1226 rows since
  2026-11-19T19:47Z, all of repository `lagrange`; 613 `start answer` and
  613 `result answer: failed: no model runner for the steward on this
  host`; 198 distinct triggers, so about three tries per ask (for example
  ask `e1f51f47` at 08:10, 08:15 and 08:20Z). Command: `awk -F'\t'` over
  columns 3 to 5, counted with `sort | uniq -c`.
- Read 2026-11-28, `systemctl cat lagrange-steward.service`: the timer runs
  `mix lagrange.loop steward --policy /etc/lagrange/steward.exs` every
  5 minutes as `lagrange-steward` in `/var/lib/lagrange/steward/lagrange`.
  The policy holds `answer-overflow-lagrange` and `answer-overflow-resher`
  with `limits: [options: ["continue", "split", "rewrite"]]`, two `rerun`,
  one `land`, one `converge` and one `deploy` entry. No steward checkout of
  `resher` exists under `/var/lib/lagrange/steward/`.
- Read at `origin/main` `7b6aafa8c`:
  `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:80`
  (`choose/3` is a stub; `converge_check/2` and `converge/2` too),
  `packages/lagrange_loop/lib/lagrange/loop/steward.ex:123` (main's
  `triggers/2` keeps the root's repository only), and
  `packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:90`
  (`File.write!` raises on a log the account cannot write).
- Reported in the brief of lane lgsteward-1128 (2026-11-28, translated): a
  pass started by hand as `dev1` crashed at `Audit.row` with permission
  denied on the audit file after it decided to act.

## Decisions

### D1. The actions module names what its host lacks

`Lagrange.Loop.Steward.Actions` gains the optional callback `lacks/1`, a
map of verb to the reason the host cannot run it, given the pass's options.
`HostActions.lacks/1` names `choose` with the text its stub returns; the
converge stub is left out, since it already escalates once per trigger.
The steward reads it once per pass, after the policy reads: an entry that
needs a lacking verb (an `answer` with `options:` and no `answer:` needs
`choose`) is left out of the matching, so it takes no trigger, runs no verb and writes no decision
row. Its refusal is a digest entry keyed by entry and reason, so it is
listed once a day; a shadow pass lists it as a record each time, which is
the steward's status read. Considered: refusing such a policy whole. Not
adopted: the other entries are sound and should act.

### D2. Backoff per entry, by reason

The state file gains `failing`: per entry, the last failure reason, the
triggers that failed with it in a row, the backoff level and the time it
ends. Three distinct triggers failing with the same reason start a backoff
of 15 minutes; a probe after it that fails the same way doubles it, up to
16 hours. A trigger of the entry met during a backoff is not tried and not
counted. A success, or a failure with another reason, resets the streak.
The thrash rule of `coding-loop/FR-367` is unchanged: it stops one trigger,
this stops a reason that every trigger meets.

### D3. Repositories of the stream with no entry

After its passes a run lists the repositories of the stream's rows,
except the steward's own rows, that no entry names, and adds one digest
entry each to the home repository's digest, keyed by repository and day.

### D4. The audit check comes first

A non-shadow run checks, before it reads the policy, that it can write the
decision log, the state file and the stream: an existing file opened for
append, else a probe file created and removed in the nearest existing
directory. A path it cannot write gives the run's only result,
`{"audit", {:error, text}}`, and the `steward` command prints it and exits
1, so systemd marks the unit failed and nothing is decided. A shadow run
keeps its own handling: it writes no stream row and names a log that took
no row.

## Risks / Trade-offs

- [A host gains a model runner] Its actions module drops `choose` from
  `lacks/1`, and the entries act again with no policy edit.
- [A backoff hides a fault that cleared] The probe after each backoff tries
  one trigger, and a success ends it.

## Migration Plan

No data migration. The state file's new key is ignored by an older
steward. Rollback: revert the commits.

## Open Questions

- Whether the `loop_host` role should write `answer:` texts in place of
  `options:` in the host policy (for example `split` for overflow asks),
  so that the steward answers by rule. Recommendation: yes, as a person's
  setting of the role, after this lands.

## Reuse record

- `Lagrange.Loop.Steward.Digest.add/5` for every report, keyed so it lists
  once a day.
- The shadow pass of `coding-loop/FR-497` as the status read.

## Forward review

### Related changes

- `pass-every-repository-the-steward-policy-names`: D3 reads the same
  repositories; a missing checkout stays its escalation.
- `retry-a-run-parked-on-a-machine-fault`: `retry` entries need no
  lacking verb; D2 bounds their failures as well.
- `read-the-stewards-standing-grants-from-one-table`: grants refuse
  entries by kind; D1 refuses by host capability. Independent.

### Options

None open. Two-way door.

### Load and time budget

One `lacks/1` call and a map lookup per entry per pass; three file probes
per run.

### Complexity

O(entries + triggers) per pass.

### Resource bounds

`failing` holds at most three trigger ids per entry.

### Recursion and re-entry

None.

### Failure and degraded mode

An actions module without `lacks/1` lacks nothing, as today.

### Security and tenancy

n/a.

### Public interface

The optional callback `lacks/1`; exit 1 of `mix lagrange.loop steward`
on an unwritable audit. Compatible.

### Observability

Digest entries of kinds `refused`, `backoff` and `no entry`; shadow
records of refused entries.

### Second and third step

The `loop_host` role writes `answer:` rule texts into the host policy.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/steward.ex:245`,
`packages/lagrange_loop/lib/lagrange/loop/steward/budget.ex:12`,
`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:79`,
`packages/lagrange_loop/lib/lagrange/loop/steward/audit.ex:90`.
