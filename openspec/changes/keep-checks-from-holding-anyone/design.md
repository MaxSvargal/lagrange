## Context

The check pipeline takes queued entries, proves them in batches on the base and lands the green ones. Its output to
development is repair tasks, never a hold (`keep-development-independent-of-checks`). Today it holds itself: a hold
has no end, a red is halved until one entry is left, environment noise is read as a red, a formatting slip sinks a
batch, and a new strict gate makes the base red for every entry.

## Goals / Non-Goals

- Goal: a hold ends by itself; an entry waits for its own red only.
- Goal: main turns red only on what a landing added.
- Non-goal: the batch size and order of `coding-loop/FR-454` to `FR-459`, the seat rules of the check host.

## Decisions

### D1. A hold is a record with an expiry

`lagrange-trainq` keeps each hold as a row (cause, set by, set at, expires at), 60 minutes by default; the person's
pause sets its own. The daemon's tick drops an expired row with an `HOLD-EXPIRED` event and forms the batch. With the
base red, the batch's check compares each failure with the base's (the `main-red.tsv` rows of the same tree, or a
rerun on the base, `testing/FR-1250`): an entry lands when it adds no failure. The hold's cause stays as a repair task
(`coding-loop/FR-557`).

### D2. Split a red batch by paths

For each failing test, the culprit candidates are the entries whose diff touches the test file or a module the test
file names (the same path map the focused tests use, `Lagrange.Loop.FocusedTests`). Exactly one candidate: it leaves
the batch with a repair task; none or several: the batch halves as today, once. A failure with no candidate that also
fails on the base becomes a base repair task, and the entries stay in the batch.

### D3. Environment lines win

A check log carrying a line of the check host's test database failing (`did not accept connections`,
`invalid_catalog_name`, `admin_shutdown`, `too many clients`, `tcp recv (idle): closed`) is no verdict, rerun once on
a free seat, whatever test lines it also prints: test failures under a dying database are the database's.

### D4. Format before the check

The landing step runs `mix format` (or the product's `format` gate command) on the merge tree's changed files on the
check host, commits a change as `Format the landing batch` on the batch branch, then checks. A format failure that
the formatter cannot fix (a syntax error) stays the entry's red.

### D5. A baseline at the gate's first commit

`Gatehouse` keeps one baseline file per step (`.gatehouse/baselines/STEP.txt`, one finding key per line: rule, path,
a hash of the line's text). A commit that adds a step or a rule writes the base's findings for it; a run fails only on
keys not in the file; `--write` only removes keys. The debt ledger reads the file as a source
(`testing/FR-1439`).

## Risks / Trade-offs

- Landing on a red base can hide a new failure behind an old one in the same test. D1 compares failing tests, not
  steps; a test red on the base and red with the entry counts as the base's. Accepted: the base repair task covers it.
- A baseline can keep old debt forever. The ledger lists it, and the baseline only shrinks.

## Evidence

MEASURED 2026-12-04 by lane lgasyncrev-1204 on 130, window 2026-12-02T14:21Z to 2026-12-04T14:21Z, from
`~dev2/orch/rswave/{status,events}.log`, `batches/`, `~dev2/orch/trainq/events.log` and the check logs
`~dev2/orch/hotfix-rsbatch-*.check.log`. Full tables: `/home/dev1/lanes/rs1202/review-async-1204.md`.

| Fact | Value |
|---|---|
| `batch.hold` minutes in 48 h | 886: `redmain-1204` 487 (2026-12-04T06:03Z..14:10Z), `credofix16-1204` 116, `final-1203` 112, `syncfix-1202` 66, `fixmain-1203` 58, five others 11-12 each |
| Hold expiry in the conveyor | none (runner.sh line 165-171) |
| Batches | 119: 45 landed (181 heads), 69 red, 3 ended without verdict, 1 environment |
| Ready to landed, 146 heads | median 261, p75 344, p90 446, max 1862 min |
| Ready heads not landed now | 79, median age 1862 min, oldest 2962 min; 8 more red alone |
| Same failing module across red logs | `Resher.Accounts.KeepAdministratorTest` 19 (2026-12-03 01:14..06:51), `ResherGates.StandardsRulesTest` 9, `Resher.Integrations.RegistryTest` 9, `Resher.ReleaseTest` 8 |
| Red logs with test-database errors | 51 of 115; 49 also print failing tests and were read as the heads' red (runner.sh line 183) |
| Format reds | `rsbatch-12041410` (17 heads, 14:13:26Z) on one file, `test/resher/edi/accounting/sending_rule_scope_test.exs`; `rsbatch-12041416` (9 heads) after it |
| Red main after landing | 64 of 66 RESHER landings; 61 `ALERT MAIN-RED resher`; 36 red logs on `credo` findings already on main |

MEASURED 2026-12-04 on the Lagrange loop host 217 (`/home/loop/loops/_loop`, the inbox and events of the 24 h before
14:40; tables in `docs/harvest/async-checks-review-2026-12-04.md`, W6, W13 and "Asks and the base"). The same holds
without an expiry exist there:

| Fact | Value |
|---|---|
| Base red hold (`red_base` item at `104cd987`) | since 2026-11-29, no expiry; `green` 1,607 commits behind main `03d420fc3`; 0 landed in 24 h |
| Load hold on the turns directory (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:33`, asked for every coding turn at `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:256`) | lifts only when load falls below the core count; "waiting: load 26.9 over 16 cores" at 14:40; 2,843 s of `dc460ede`'s 6,939 s idle |
| `harness:network` asks left open after a later green of the same loop | `dc460ede` green 10:54, `1a95cf0b` green 10:04, both asks still in the inbox at 14:40 |
