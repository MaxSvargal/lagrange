## Context

Three independent defects, each in one module:

- `Gatehouse.OpenSpec.TaskCommit.message/3` builds the subject from the
  first sentence of the task text, markers stripped, cut at 50
  characters. `mix gatehouse.openspec.task_commit` parses only
  `--trailer`. RESHER's commit-msg hook refuses Cyrillic
  (`verification/FR-1041`), and RESHER's `tasks.md` is Russian by its
  own rule.
- `Gatehouse.Handback.check/4` clones `deps` and `_build` into the trial
  worktree. `Gatehouse.Preflight` there reports "<dir>/node_modules is
  missing". `Gatehouse.OpenSpec.LaneNew.node_modules/3` installs them in
  a new lane, but it lives in `gatehouse_openspec`, which `gatehouse`
  cannot depend on.
- `Lagrange.Loop.Accounts.pool/1` with no profile `accounts:` gives the
  default account `env: []`, so the agent CLI inherits
  `CLAUDE_CONFIG_DIR` from the process. `LimitHold.account/0` and
  `Skills` read the same variable. A signed-out dir is found only when a
  turn's stream says so (`Agent.Cli`'s not-signed-in reason), after the
  run started.

## Goals / Non-Goals

**Goals:**

- A product whose tasks are not in English commits each task with an
  English subject, from a lane and from the loop.
- The trial merge runs on a tree as complete as the lane's.
- The loop's turns run on a config dir the loop names, checked signed in
  before any turn.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Subject sources, first present wins

`--subject TEXT` (a lane's explicit choice), then `{subject: TEXT}` on
the task line (the author's choice, read by both the lane and the
loop), then the closing note's optional `subject` (the loop's coder).
Each goes through the same first-sentence cut at 50 characters. With
none of them, the subject is the change's title and the task id
(SCR-002): the change name without a leading number, hyphens read as
spaces, first letter capitalised, cut at a whole word so the subject
with the id fits 50 characters. The task's text is never the subject:
it is a test plan, and in a product whose tasks are not English the
product's commit-msg hook refuses it. `TaskCommit.message/4` takes the
given subjects in its options; the trailers stay as they are.

Considered: translate the subject automatically. Not adopted: it needs a
model call in a commit path. Considered: a clause cut of the task text
(SCR-001). Superseded by SCR-002: a cut of text in another language still
fails the hook.

### D2. The note's subject is an optional summary

`Lagrange.Loop.Prompt` adds the `subject` field to the closing note's
schema as optional, described as a short English summary of the task's
change. It is never required: without it the title and the task id are
the subject. The runner passes it to `TaskCommit` below the marker.

### D3. node_modules beside each tracked package.json

`Gatehouse.Handback` lists the lane's tracked `package.json` files with
`git ls-files`, and for each one's directory clones `node_modules` with
the same `cp -c -R` it uses for `deps`, when the lane holds it. A
tracked `assets/package.json` without `assets/node_modules` is a finding
before the merge, naming `assets` and that the lane's setup (`mix
gatehouse.lane.new`) installs it; `assets` is the one directory that setup
installs (`Gatehouse.OpenSpec.LaneNew.node_modules/3`), and any other
tracked `package.json` without `node_modules` is skipped (SCR-003). `LaneNew` is not called: the hand-back copies, it does not
install.

### D4. The default account's config dir is a loop setting

`loop: [config_dir:]` in the product's settings, default
`Path.join(System.user_home!(), ".claude")` of the loop's user. The
default account's `env` sets `CLAUDE_CONFIG_DIR` to `config_dir:` when it
names one and unsets it otherwise, so the CLI reads its own default: the
CLI on macOS reads a named default dir as signed out (SCR-005). The account's
dir is still `~/.claude` for its limit holds, and
`LimitHold.account/0` and `Skills` read it through `Config` instead of
the environment. An account named in the host profile keeps its own dir.

### D5. The sign-in check runs with the start checks

`Lagrange.Loop.Preflight.run/2` gains a check that calls
`auth_status/1` on the agent with each account's environment. `:ok`
passes; `:unknown` passes and is named in the start event; when every
account answers `{:error, reason}` the start refuses with one reason per
account: the dir, the status and the account's login command. The
callback is the one `batch-the-tasks-that-need-a-signed-in-cli` D2
defines; this change adds it if that change has not landed.

## Reuse record

- `Gatehouse.OpenSpec.TaskCommit.summary/1`: adopted for every source.
- The mix task's `OptionParser` and its refusal path: extended with
  `--subject`.
- `Gatehouse.Handback`'s `clone/2` for `deps`: adopted for
  `node_modules`.
- `Gatehouse.OpenSpec.LaneNew.node_modules/3`: considered and not
  adopted (D3).
- `Lagrange.Loop.Accounts.pool/1` and `login/1`: extended; the login
  command is reused in the refusal.
- `auth_status/1` from `batch-the-tasks-that-need-a-signed-in-cli` D2:
  adopted.
- `Lagrange.Loop.Preflight.run/2`: extended with one check.

## Risks / Trade-offs

- [A clone of a large `node_modules` slows the hand-back] → `cp -c` is a
  copy-on-write clone on the hosts that run hand-backs; measured for
  `deps` today.
- [A loop deliberately started under another config dir] → It names the
  dir in `config_dir:`; the default no longer follows the shell.
- [`claude auth status` changes its output] → An unreadable answer is
  `:unknown`, which never blocks.

## Migration Plan

No data migration. A host whose loop relied on an inherited
`CLAUDE_CONFIG_DIR` sets `config_dir:` before the deploy; the start
check names the dir it read if it does not. Rollback: the old code
ignores `config_dir:` and `{subject:}`.

## Open questions

Decided 2026-11-15 by a person (standing permission 13): each
recommendation below is taken.

- The default `config_dir`: `~/.claude` of the loop's user, or refuse to
  start without an explicit `config_dir:`? Recommendation: `~/.claude`,
  since the sign-in check now names it on a refusal.

## Evidence

MEASURED 2026-11-15 (orchestrator's report, RESHER lanes): a `mix
gatehouse.openspec.task_commit` of a task with Russian text was refused
by RESHER's commit-msg hook; `mix gatehouse.handback` failed in preflight
with "assets/node_modules is missing" on a lane that held it; a loop
started from an orchestrator session ran the agent CLI with that
session's `CLAUDE_CONFIG_DIR`. MEASURED 2026-11-15 in this repository at
`server/main` by reading `task_commit.ex`, `handback.ex` (the clones of
`deps` and `_build` in `check/4`) and `accounts.ex` (`pool/1` with
`env: []`). Records: `docs/agents/measurements.md`.
