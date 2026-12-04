## Why

The owner's requirement of 2026-12-04 (translated): checks are fully asynchronous to development; a check never slows
the work that follows, in any way. On 2026-12-04 the owner also approved that a new strict gate enters with a
baseline, so only new violations turn main red.

`keep-development-independent-of-checks` keeps development from waiting on checks. This change keeps the check
pipeline itself from holding anyone: today a red or a hold in it stops landing for everyone, and a red main is the
normal state after a landing. Measured on the RESHER conveyor and train queue on 130, 2026-12-02T14:21Z to
2026-12-04T14:21Z (review `/home/dev1/lanes/rs1202/review-async-1204.md`, design.md Evidence):

- Landing holds ran 886 minutes in 48 h with no expiry; the longest, `redmain-1204`, 487 minutes. Ready heads waited a
  median 261 minutes to land; 79 still wait, median 31 hours.
- 69 of 119 batches were red. The same failing test module came back in up to 19 red logs: halving re-runs one red in
  every half instead of making one fix task. 51 red logs carried the check host's test-database errors, and 49 of
  them were still counted as the heads' red.
- One unformatted test file sank a 17-head and then a 9-head batch; a formatter could have fixed it in the check.
- 64 of 66 RESHER landings were followed by a red prepush of the new main, 36 red logs on `credo --strict` findings
  that were on main already: a strict gate without a baseline makes every landing look red.

The approved `repair-a-red-hotfix-in-a-repair-lane` and `keep-coding-while-the-train-proves` (`coding-loop/FR-557`)
send a returned entry back as a repair run; they do not bound a hold, isolate a culprit by its paths, fix a
mechanical red or baseline a gate.

## What Changes

- **Every landing hold expires (`coding-loop/FR-2023`).** A hold on the landing queue (a red base, a named fix
  awaited, a person's pause) carries an expiry, 60 minutes unless the person's pause names another. At expiry the
  queue forms its next batch on the base as it is and lands each entry whose check shows no failure the base lacks;
  the cause stays open as a repair task.
- **A red check becomes a fix task and holds no one (`coding-loop/FR-2024`).** A red batch is split by the paths of
  its failures, not by halves: an entry whose diff touches a failing test or the module under it leaves the batch as
  the culprit with a repair task for the next free slot; the rest are checked again at once. A failure that also fails
  on the base is the base's: a repair task on the base, no entry held. A run whose log shows the check host's test
  database failing is no verdict, whatever else it prints.
- **The checker fixes mechanical reds (`coding-loop/FR-2025`).** Before its check, the landing runs the product's
  formatter on the merge tree's changed files and commits the result on the batch branch; a format red never reaches
  an entry.
- **A new strict gate enters with a baseline (`testing/FR-1834`).** A gate step or a rule added to a step records
  the findings the base has as its baseline at the commit that adds it; the step fails only on a finding the baseline
  lacks, and the baseline only shrinks.

## Non-Goals

- When development starts: `keep-development-independent-of-checks`.
- The seat and load rules of the check host: `give-a-landing-gate-its-own-idle-floor` and the approved admission
  changes.
- Fixing the findings a baseline holds: the debt ledger (`keep-a-debt-ledger-the-gates-fill`) lists them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2023` to `coding-loop/FR-2025` (added).
- `testing`: `testing/FR-1834` (added).

## Metric

- Minutes the landing queue was held, per day (`coding-loop/FR-2023`). Baseline: 886 in 48 h. Target: at most 60 per
  cause. Falsified by one hold older than its expiry with an entry waiting.
- Ready to landed, median (`coding-loop/FR-2024`). Baseline 261 min. Target: the batch's own check time plus one
  batch.
- Red runs of one failing module per cause. Baseline up to 19. Target 1, then a repair task.
- Landings followed by a red main on findings older than the landing (`testing/FR-1834`). Baseline 36 credo reds in
  48 h. Target 0.

## Impact

- `lagrange_host`: `lagrange-trainq` (hold expiry, path split, environment no-verdict, format before check).
- `lagrange_loop`: `Lagrange.Loop.Land` and the steward (repair tasks from a red, base repair tasks).
- `gatehouse`: the gate step registry and its baseline store (`testing/FR-1834`).
- Depends on `keep-coding-while-the-train-proves` (`coding-loop/FR-557`); uses `attribute-repeat-failures-to-the-base`
  (`testing/FR-1250`) for the base attribution where built.

## Consumers

- The Lagrange train queue and every product landing through `lagrange-trainq`.
  - Cost: a format run per batch on the check host, seconds.
  - Escape hatch: a person who wants a longer pause sets its expiry; no hold is without one.
- RESHER, whose `credo --strict` and Cyrillic lint get a baseline (review plan lane 5) until its pin reaches
  `testing/FR-1834`.
