## Context

A coder session is one agent CLI process whose transcript, one JSON object per line, lands in the account's `.claude/projects/PROJECT/SESSION.jsonl`. The loop store keeps events by kind (`packages/lagrange_loop/lib/lagrange/loop/store/event.ex`), the health pass (`coding-loop/FR-1616`) turns findings into alert items (`coding-loop/FR-1617`), and `Lagrange.Loop.Weights` prices tokens by kind. The pass joins these.

## Evidence

Read on 2026-11-28 as dev1 with a throwaway script over `~/.claude/projects/-home-dev1-loops--loop-slots-*/*.jsonl` (counts only, no text printed), the last 14 days, 296 coder sessions:

- Rounds: sum 6546, median 16, p90 49, max 118.
- Peak context per session: median 60,547 tokens, p90 149,913, max 262,506.
- Price-weighted tokens per session: median 194,712, p90 828,045, max 2,454,703.
- Rounds before the first edit: median 10, p90 29, max 62.
- Polls of a session's own files: sum 861, p90 9, max 30 in one session; repeated reads of one file: sum 16, max 8.
- Tool output per session: sum 24,469,699 bytes, median 64,851, p90 202,772, max 372,379.
- Output bytes by class, all 296 sessions: `cat` 7,063,621 (883 calls), `sed` 4,923,169 (1,133), `grep` 2,982,916 (857), `git grep` 1,196,561, `ls` 1,192,112, `Read` 632,219, `git status` 606,381, `mix format` 465,509 (227 calls), `wait-loop` 463,682 (201 calls).
- Week over week: 205 sessions this week and 91 the week before; bytes of `cat` 5,571,131 against 1,492,490, `git status` 555,554 against 50,827, `git grep` 966,946 against 229,615, `ls` 926,321 against 265,791. Per session, `git status` grew 4.9 times and `cat` 1.7 times.

Nothing in the repository read any of this before: `findings/1` of `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:134` calls the steward, units, ticks and asks checks only.

## Goals / Non-Goals

Goals: a row per session in the store, a top-10 table, alerts on bounds, drafts on growth, an installed timer. Non-goals: the proposal's.

## Decisions

- **D1. One module reads one transcript to a map of counts.** `Lagrange.Loop.Waste.Session.figures/2` takes decoded lines and returns string-keyed counts, command classes and a file base name, so a row can go into an event's JSON data and no text leaves it. Rounds and context come from `Lagrange.Loop.Agent.Stream.calls/1`, which already counts one call once.
- **D2. Command class = first word, plus the second for `mix`, `git`, `ssh` and the like.** Past `cd`, assignments and wrappers (`nice`, `env`, `timeout`); `wait-loop` for `sleep`, `until`, `while`; `other` for anything that is not a plain word, so no command text becomes a key.
- **D3. A poll is a read of a file the session itself wrote** by `>`, `>>` or `tee` earlier; a repeated read is a `Read` of the same path more than once.
- **D4. One `waste` event per session and round count.** A session still running at the next night is recorded again with more rounds; the newest row of a session wins in the table.
- **D5. Bounds are health limits.** 100 rounds, 200,000 peak tokens, 20 polls, 5 repeated reads and 100,000 bytes of one class in one session; they are in `Lagrange.Loop.Waste.limits/0` and the health pass's `limits` option overrides them.
- **D6. Growth means a class's bytes per session this week at least 1.5 times the week before's, over 100,000 bytes, with 5 sessions in each week.** Bytes per session, not totals, because the number of sessions itself doubled (205 against 91). The draft is written under a drafts directory (the steward's state directory on the host), once per class and ISO week, and each write is a `waste_draft` event; `waste-draft:NAME` alerts for a week.
- **D7. The host reads other accounts' transcripts through a read grant.** The service's `ExecStartPre=+` collector gives the steward `r-X` on each loop account's `.claude/projects` (and `--x` on the two directories above it), nothing else; `ExecStart` runs as the steward like the health pass.

## Risks / Trade-offs

- [A transcript format change in the agent CLI] -> an unknown shape gives zero rounds and the session is skipped; the table then shows fewer rows, and the test fixtures name the fields read.
- [Command text in a key] -> classes are matched against a plain-word pattern, else `other`.
- [Read grant on another account's directory] -> read-only, limited to `projects`, installed by the role and visible in its tasks.
