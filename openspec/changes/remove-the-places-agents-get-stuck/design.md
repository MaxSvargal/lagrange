## Context

The owner asked for coding agents that never get stuck. This design
counts where they lost turns, stopped or waited, and ranks the fixes by
the turns they save.

Method, MEASURED 2026-11-05 on the dev machine, read only:

- **Transcripts.** One orchestration session and its 104 agent
  sessions, 2026-11-02 to 11-05: 16,637 tool calls, 14,377 of them in
  lanes. A refusal is a tool result marked as an error whose text names
  a hook, a harness rule or a gate; an episode is the run of calls from
  a refusal to the next call that does what the refused one meant to.
  Calls per episode are an upper bound: a recovery often does other
  work too.
- **Catch ledger.** `<git-common-dir>/gatehouse/ledger.tsv`, 58,260
  rows, 2026-10-28 to 11-05: 1,789 `precommit` runs, 563 of them
  failed (31%).
- **Git.** 1,073 non-merge commits since 2026-10-28, read for fix-up
  subjects (format 6, ceiling 18, ratchet 16, renumber 6, flake 5).

Nothing below quotes a transcript; the counts were made with `jq`,
`awk` and `grep` over local files that are not in the repository.

### Friction, MEASURED 2026-11-05

| # | Cause | Count | Tool calls lost (estimate) | Source |
|---|---|---|---|---|
| 1 | A third-party plugin's `PreToolUse` hook runs `mix precommit` before any command matching `git ... commit`, in the session's project, not the lane's checkout | 64 refusals: 29 on commands that were no commit, 35 on lane commits graded against another repository or with missing deps; 443 commits waited on it (median 48 s, p90 182 s, 9.7 h; a merge takes 3 s) | 475 (48 episodes x 9.9), plus 5.5 h of waiting | transcripts |
| 2 | An edit refused because the file was read with `cat` or `sed`, not the read tool, or was formatted after the read | 65 refusals in 31 lanes (61 "not read", 4 "modified since read") | 250 (47 x 5.3) | transcripts |
| 3 | A gate or test command passes the shell tool's 2-minute default and moves to the background | 136 commands (33 `precommit`, 19 `mix test`, 13 `openspec`, 5 `prepush`, 66 other); then 202 polls of output files, 17 turns ended "waiting" in 8 lanes, 6 stale notifications after a hand-back | 220 | transcripts |
| 4 | Context compaction | 107 in 61 of 100 lanes; about 32 in the orchestrator | 210 (2 per compaction, a guess) | transcripts |
| 5 | A path-guard hook of the session's project, foreign to the lane's checkout | 73 refusals: 44 read-only commands (a `>` in a pattern read as a write), 9 approvals by a lane, 20 real writes | 120 (49 x 2.5) | transcripts |
| 6 | `precommit` fails on `format` | 113 runs, 42 with `format` the only failure; each is `mix format` plus a rerun (median 80 s) | 115 | ledger |
| 7 | The `commit-msg` hook refuses | 30 refusals in 21 lanes: 21 body past 72 columns, 10 subject length, 5 lowercase subject | 73 (25 x 2.9), 62 min | transcripts |
| 8 | Two lanes take the same requirement id | 50 ids across 35 change pairs; 13 detections in 7 sessions; 6 renumber commits on `main` | 50 | `mix gatehouse.openspec.ids`, git |
| 9 | Status by hand | 39 `sed` edits of a status line (19 draft to in-progress, 2 in-progress back to draft); 5 approvals refused as "only a draft is approved" | 45 | transcripts |
| 10 | Blocked `sleep` | 13 | 15 | transcripts |

Below the top ten: 11 permission-classifier denials, 11 errors from a
shell output filter, 7 calls of tools a subagent may not use, and 3
Python attempts in a repository that forbids it. Together under 40
calls.

The gate failures that are findings, not friction (`package_surface`
372 failed runs, `source_rules` 230), and gate wall time (`mix
precommit` 253 timed runs, median 80 s, p90 431 s; `mix test` 465,
median 30 s; `openspec.check` 143, median 29 s) belong to the
gate-speed and budget changes named in the proposal's Non-Goals.

### What the rows have in common

Rows 1 and 5 are hooks of the wrong project: a Lagrange lane started
from another repository's session inherits that repository's hooks and
plugins, as `hand-back-a-lane-after-a-trial-merge` D4 found. Rows 2, 3
and 10 are harness rules an agent meets again in each lane because no
lane is told them. Rows 6 and 7 are refusals of a defect the platform
can repair itself. Rows 8 and 9 are bookkeeping the tools could do. Row
4 shrinks with quieter output (`run-fewer-quieter-gates-within-a-budget`)
and fewer recovery calls; this change has no part of its own for it.

## Candidates

| Candidate | Verdict | Evidence |
|---|---|---|
| Auto-format staged files | Keep, refined: only files whose working copy equals the staged copy | Row 6. Formatting a partly staged file would stage edits the author did not stage |
| `mix gatehouse.commit` or a commit-message helper | Refine into a repairing `commit-msg` hook; reject the wrapper | Row 7. 26 of 36 reasons are mechanical. A wrapper is one more entry point an agent must remember; `git commit` already calls the hook |
| Id reservation in `id_next`, per lane, released on merge | Keep, as its own change | Row 8 |
| `approve` accepting in-progress with a flag | Keep as `--reapprove` | Row 9: 2 lanes set a status back to draft to get an approval |
| "Never end a turn on a wait" rule and a stop hook | Keep, on `SubagentStop` only | Row 3. A main session is woken when its job ends; a subagent that ends its turn is gone |
| Friction ledger and a weekly top-causes report | Keep, as its own change | This design took a day of transcript reading; the next one should take one command |
| Fix-it hints in every refusal | Keep, for refusals outside gate steps | Rows 7 to 9. Gate steps already name `mix fix` and their docs |
| `mix gatehouse.preflight` | Reject | `precommit` is already diff-scoped, and `hand-back-a-lane-after-a-trial-merge` adds the hand-back gate; a third entry point splits the habit without catching more |

## Decisions

### D1. The `commit-msg` hook repairs before it refuses

`.githooks/commit-msg` calls a new gatehouse script,
`priv/githooks/commit-msg-repair`, before its checks. The script edits
the message file in place, which git allows in this hook:

- capitalises the first letter of the subject;
- drops one final period from the subject;
- rewraps a body paragraph at 72 columns when a line of it is longer,
  leaving alone trailers, indented lines, lines whose overflow is one
  token (a URL) and the `commit --verbose` diff.

What remains refused needs judgment: a subject over 72 characters, a
placeholder subject, a past-tense opening, a missing blank line 2,
Cyrillic. Merge, revert and autosquash subjects stay exempt. The hook
prints one line per repair (`commit-msg  repaired: body rewrapped at
72`) so the author sees the change in the commit output.

Alternative: refuse as today and add a `mix gatehouse.commit` that
formats a message (rejected above). Alternative: shorten a long subject
(rejected: a cut subject says less than the author meant).

### D2. A `pre-commit` hook formats what is staged

Gatehouse ships `priv/githooks/pre-commit`; Lagrange's `.githooks`
gains a `pre-commit` that calls it. For each staged `.ex`, `.exs`,
`.heex` file whose working copy equals its staged copy (`git diff
--quiet -- <file>`), it runs `mix format` on those files and stages
them again. A staged file with unstaged edits is not formatted; if `mix
format --check-formatted` fails on it, the hook refuses and names both
commands. With no Elixir file staged, the hook exits without starting
`mix`. It runs `mix format` once for all files, under the project's
`.formatter.exs`.

Alternative: run `mix format` on the whole tree (rejected: it rewrites
files outside the commit). Alternative: leave it to `mix fix` (kept for
the other steps; `format` is the one fix safe to apply unasked).

### D3. Each refusal ends with a `fix:` line

One table, `gatehouse`'s `priv/refusal_fixes.tsv` (key, line), maps a
refusal key to one line: a command when one repairs it, else the doc
section. `Gatehouse.Refusal.fix/1` (new) reads it for `approve`,
`status` and `ids`; the `commit-msg` and `pre-commit` hooks read it with
`awk`, so a hook starts no VM for its message.
Examples:

| Refusal | `fix:` |
|---|---|
| status says a draft has work | `mix gatehouse.openspec.status --fix` |
| `approve`: change is in-progress | `mix gatehouse.openspec.approve <change> --reapprove` |
| id collision | `mix gatehouse.openspec.ids` names the next free id; renumber the draft |
| subject over 72 | `docs/commit-conventions.md#subject` |
| staged file needs formatting, has unstaged edits | `mix format <file> && git add <file>` |

Because the table is one file, a test lists every refusal key the code
raises and fails on one without a row.

### D4. `--reapprove` approves an amended in-progress change

`mix gatehouse.openspec.approve <change> --reapprove` takes the same
path as an approval (strict validation, status check, proposed
contract, escalation, actor rules: an agent is still refused) for a
change whose status is `in-progress`, and leaves the status
`in-progress`. Without the flag the refusal stays, with its `fix:`
line: re-approving work in progress is a different act from approving a
plan, and the person should say it is meant.

### D5. A subagent does not end its turn on a running job

The gatehouse-openspec plugin adds a `SubagentStop` hook,
`stop-on-running-job.sh`. It reads the transcript the hook input names
and lists the background shells the session started whose completion
it has not seen and that it did not stop. If any, and the input's
`stop_hook_active` is false, it blocks the stop once with: the job ids,
and "wait for it with a Monitor until-loop, or stop it with TaskStop,
then finish". With `stop_hook_active` true it lets the stop through, so
it never loops. It reads with `jq` and `grep` and makes no network
call. Alternative: the skill rule alone (kept as well; row 3 shows the
rule was known to some lanes and broken anyway). Alternative: block on
`Stop` in the main session too (rejected: the harness wakes a main
session when its job ends, so ending there is waiting, not leaving).

### D6. The lane skill states the harness rules

`lagrange-lane-protocol` (`coding-loop/FR-147`) gains a short section:

- read a file with the read tool before editing it, and read again
  after a formatter ran;
- never `sleep`; wait with a Monitor until-loop;
- run `mix precommit`, `mix test` and `openspec` in the foreground with
  a 10-minute timeout; only `prepush` goes to the background;
- never end a turn while a job you started runs;
- stop your background jobs before the hand-back;
- send long output to a file and read its tail;
- no Python; English only in the repository.

### D7. Lagrange lanes run with Lagrange's agent environment

`hand-back-a-lane-after-a-trial-merge` D4 gives Lagrange a
`.claude/settings.json` and names starting lanes from a Lagrange
session as the fix. Two additions:

- the settings turn off the third-party `elixir` plugin
  (`enabledPlugins`), whose commit hook runs `mix precommit` a second
  time, synchronously, and whose edit hook reruns compile and credo on
  each `.ex` edit; gatehouse's own hooks cover both;
- `lagrange-orchestrator` says a Lagrange orchestration starts in a
  Lagrange checkout, and the session-start mismatch message
  (hand-back D4) names that step.

This needs the owner's decision (see Open Questions): it changes the
environment every Lagrange session gets.

## Ranked plan

By tool calls saved, from the table:

| Rank | Part | Saves (calls) | Where |
|---|---|---|---|
| P1 | Lagrange session, `elixir` plugin off (D7) | about 600 (rows 1 and 5), and about 5.5 h of commit waiting (443 x 45 s) | this change, with hand-back D4 |
| P2 | Lane rules and the stop hook (D5, D6) | about 500 (rows 2, 3, 10) | this change |
| P3 | Repair at the commit (D1, D2) | about 190 (rows 6, 7) | this change |
| P4 | Id reservation | about 50 (row 8) | `reserve-requirement-ids-for-each-lane` |
| P5 | `fix:` lines and `--reapprove` (D3, D4) | about 45 (row 9), and shorter recovery after any refusal | this change |
| P6 | Friction ledger and weekly report | none directly; it measures the rest | `count-every-refusal-an-agent-meets` |

Linked, not covered: compaction (row 4) by
`run-fewer-quieter-gates-within-a-budget`; gate wall by the gate-speed
changes; ceilings and ratchets by `budget-the-ratchets-with-headroom`;
the background commit gate and renumbering at the trial merge by
`hand-back-a-lane-after-a-trial-merge`; hooks that grade the wrong
checkout by `keep-agent-hooks-on-their-own-checkout`; flakes by
`name-the-load-flakes-and-fix-them-at-their-causes`.

## Reuse record

- `.githooks/commit-msg` and `priv/githooks/commit-msg-text`: kept; the
  repair script runs before them.
- `Gatehouse.Githooks.install/2`: unchanged; `pre-commit` sits beside
  the shipped hooks.
- `Gatehouse.OpenSpec.Approve.approve/3`: gains a `reapprove:` option on
  the existing path.
- `mix gatehouse.openspec.status --fix` and `mix gatehouse.fix`: named
  by `fix:` lines, not replaced.
- The plugin's `hooks.json` and `session-start.sh`: extended.
- Considered: `git interpret-trailers` for the rewrap (rejected: it
  parses trailers, it does not wrap); `fmt -w 72` (rejected: it joins
  trailers and indented lines).

## Enforcement

- `verification/FR-1100` to `verification/FR-1104` in the `gatehouse`
  and `gatehouse_openspec` suites, over fixture repositories and fixture
  transcripts.
- `mix gatehouse.hooks.check` (`verification/FR-1052`) already runs the
  enabled plugins' `Bash` hooks on read-only commands; with D7 it finds
  no third-party commit hook in a Lagrange session.
- The friction ledger of `count-every-refusal-an-agent-meets` counts
  rows 1 to 10 each week; a row that does not fall says a part did not
  work.

## Risks / Trade-offs

- **A repaired message differs from what the author typed.** The hook
  prints each repair, and only layout changes; words never do.
- **The `pre-commit` hook runs `mix`.** It starts only when an Elixir
  file is staged and formats only those files. MEASURED 2026-11-06,
  load average 4 to 6, warm build, the hook run from Lagrange's top
  level as git runs it: one staged `.ex` file 2.12, 1.65 and 1.78 s
  (median 1.78 s, target under 3 s); none staged 0.02, 0.03 and 0.02 s
  (median 0.02 s, target under 0.1 s).
- **The stop hook reads a transcript format the harness owns.** If the
  format changes, the hook finds no job and lets the stop through; it
  fails open, and the skill rule still holds.
- **Turning off a plugin a person uses elsewhere.** `enabledPlugins` in
  Lagrange's project settings affects Lagrange sessions only.
- **Estimates.** Calls per episode are upper bounds and compaction cost
  is a guess; the ledger of `count-every-refusal-an-agent-meets`
  replaces them with counts.

## Open Questions

Owner decisions, each with a recommendation:

1. **Agent environment for Lagrange lanes.** A (recommended): start
   Lagrange orchestrations from a Lagrange checkout and turn the
   `elixir` plugin off in Lagrange's settings (D7). B: keep sessions
   rooted elsewhere and work around each foreign hook as
   `keep-agent-hooks-on-their-own-checkout` D5 documents. A removes rows
   1 and 5 at their cause; B keeps both and their 5.5 h.
2. **Commit-message defects.** A (recommended): the hook repairs layout
   and refuses only what needs judgment (D1). B: a strict hook and a
   `mix gatehouse.commit` wrapper. `.githooks/**` is read-only to an
   agent, so approving this change is the person's leave to edit it.
3. **A subagent ending on a running job.** A (recommended): the
   `SubagentStop` hook blocks once (D5) and the skill states the rule.
   B: the skill rule only.


Answered by the orchestrator on the owner's behalf under standing grant
13, 2026-12-03: A for all three, as recommended.
