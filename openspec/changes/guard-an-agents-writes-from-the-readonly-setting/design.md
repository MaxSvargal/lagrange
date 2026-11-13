## Context

See proposal.md, "Why". What exists today:

- `Gatehouse.Readonly` reads `readonly:` from the working tree and from
  the base's `.gatehouse.exs`, and grades the diff at the commit. It
  blocks an agent and reports anyone else (`Gatehouse.Actor`).
- The plugin's `PreToolUse` hooks are `precommit.sh` (the commit gate,
  `verification/FR-1050`), `actor-env.sh` (prefixes a subagent's command
  with `export GATEHOUSE_ACTOR=agent;`) and, in Lagrange's own settings,
  `contract-guard.sh` (`testing/FR-1035`, `Write` and `Edit` of a
  change's `contract.yaml`). None reads a shell command's writes.
- `Lagrange.Loop.Prompt.settings/0` gives loop sessions one
  `PostToolUse` hook, the soft-limit message (`coding-loop/FR-053`).
- `Gatehouse.OpenSpec.HooksCheck` (`verification/FR-1052`) runs every
  `Bash` `PreToolUse` hook over read-only commands and fails on a
  refusal. `Gatehouse.OpenSpec.PersonFiles` covers person-only actions
  and has no hook.
- Approved, not built: `run-a-person-gated-command-after-a-chat-answer`
  (`verification/FR-1139`, a `Bash` hook that refuses listed commands
  until a person answers) and `route-each-task-to-the-platforms-command`
  (`verification/FR-1155`, a hook on `Write`, `Edit` and `Bash` that
  starts no Mix). Neither guards paths. `remove-the-places-agents-get-stuck`
  measured the cost of a text-matching path guard (row 5: 73 refusals,
  44 of them read-only commands) and keeps `FR-1052`.
- RESHER's guard (`protected_paths.sh`, 143 lines; `shell_writes.awk`,
  1730 lines; 237 checks and 19 fault injections) is the reference. It
  reads its own regex list, not `readonly:`.

## Goals / Non-Goals

**Goals:** refuse, before it runs, an agent's write to a path the
`readonly:` setting protects, through any tool, with no refusal of a
read; keep the guards themselves from being switched off by an agent;
one setting for the hook and the gate.

**Non-Goals:** see proposal.md. In addition: the guard does not judge
whether a write is right, only whether it lands on a protected path;
it does not replace the `readonly` step, which stays the guarantee for
what a command line does not show.

## Decisions

### D1. The parser is awk run from bash, not Elixir

A `PreToolUse` hook runs before every `Bash` and edit call of every
session, in series with the call. MEASURED 2026-11-14 on the dev machine
at load average 103 (three runs each): `elixir -e ':ok'` took 3.7 to
11.2 s, `erl -noshell -boot start_clean -eval 'halt().'` 0.16 to 2.9 s,
and RESHER's `protected_paths.sh` on `grep -rn "a > b" lib | head` 0.05 s.
A guard that starts a BEAM would add seconds to each call on a loaded
host and would break the 10 s bound of `mix gatehouse.hooks.check`.

Alternatives: an escript (still a BEAM boot per call); a resident Elixir
daemon over a socket (a lifecycle per session, stale code after a pull,
and a hook that fails when the daemon is gone); matching the command's
text (forbidden by `verification/FR-1052` for the false refusals above).
`verification/FR-1155` already sets "starts no Mix" for a per-call hook.

The awk runs on BWK awk (macOS) and on gawk or mawk (Linux CI); it uses
no extension of either. The tests run it under each that the host has.

### D2. Port RESHER's parser, do not write a second one

RESHER's parser already reads bash as bash does (quotes, heredocs,
comments, `cd`, `-C`, subshells, substitutions) and its 237 checks name
the gaps a first version missed. It is the same owner's code, so it is
ported: comments translated to English, RESHER's approve detection and
its regex-list loading removed, and the list read from the export
(D3). Its check cases become the ExUnit corpus of the guard's tests,
run through the hook as `HooksCheck` runs hooks. RESHER's clean-room
read guard is not ported, read or named; a product's fingerprints reach
the guard as `readonly_deny:` patterns (D8).

### D3. The hook reads an exported list

`.gatehouse.exs` is Elixir terms, which awk cannot read. `mix
gatehouse.readonly --export` resolves the protected set with
`Gatehouse.Readonly`'s own reading (working tree and base) and writes
`<git-dir>/gatehouse/readonly.tsv`, where `<git-dir>` is the worktree's
own git directory:

```
digest	<sha256 of the tree's .gatehouse.exs>	<blob id of the base's>
glob	<glob>	<POSIX ERE>
allow	<glob>	<POSIX ERE>	<reason>
deny	<POSIX ERE>	<reason>
```

The git directory is per worktree, untracked, kept by `mix clean`, and
protected by `verification/FR-1229`, so an agent cannot empty the list.
`Gatehouse.Glob` gains an ERE form of the same grammar; `FR-1231/S3`
holds both forms equal over generated paths. The plugin's `SessionStart`
runs the export with its preparation steps.

On a miss the hook does not run Mix (D1). A stale list (digests differ)
still protects what it held, and `readonly:` changes only through a
person's commit, so the hook judges by it and says once per session
which command refreshes it. With no list it guards the built-in paths.

Alternatives: the hook parses `readonly:` with awk (rejected: arbitrary
Elixir terms); the hook runs the export on a miss (rejected: seconds per
miss, D1); a tracked derived file (rejected: a second copy in git that a
merge can leave stale).

### D4. Delivery: the plugin and the loop's layer, no settings installer

The guard is an entry in the plugin's `hooks.json`, called through
`${CLAUDE_PLUGIN_ROOT}`, and an entry in the loop's settings layer,
called by the absolute path of the resolved `gatehouse_openspec`'s
`priv`. `mix gatehouse.install` already enables the plugin
(`testing/FR-1137`).

Alternative: a `mix gatehouse.githooks`-like task writing the hook into
`.claude/settings.json`. Rejected: the entry needs a script path, which
differs per clone and per dependency layout (`deps/gatehouse_openspec`,
`../lagrange/packages/gatehouse_openspec`, a worktree beside either), so
the file would differ per checkout or point at the wrong copy;
`.claude/settings.json` is itself a guarded path (`FR-1229`), so the
task's writes would be a person's to commit. `hooks.check` (`FR-1052`)
catches a project that sets `readonly:` and runs no guard.

A session with both the plugin and the loop's layer runs the guard
twice, about 50 ms more per call, with the same verdict. Accepted over a
rule that guesses whether the plugin is enabled.

### D5. The checkout and the set a path is judged by

A path is judged by the nearest directory above it, after symbolic links
are resolved, that holds `.gatehouse.exs`, as `verification/FR-1050`
finds a commit's checkout, so a lane's write is graded by the lane's
list, whatever the session's `cwd`. A path whose parent does not exist
yet is resolved through its nearest existing ancestor. The globs are the
union of the tree's and the base's, as the step reads them. An allow
counts only when both hold it, so a branch cannot widen its own leave
even in a product whose `readonly:` lacks `.gatehouse.exs`.

### D6. Where the guard refuses what it cannot know

A construct whose writes are unknown is refused only when it names a
protected path or hands an unknown operand to a writing program, and
passes otherwise. This keeps the user rule (a read is never refused) and
`FR-1052`, and still closes `xargs rm`, `find -exec rm` and a shell run
on a variable. What a program writes without showing it on its command
line (a Mix task, a script, `make`) passes the guard and meets the
`readonly` step at the commit. Each refusal starts with `write guard:`
so the friction ledger (`count-every-refusal-an-agent-meets`) can count
it, and ends with the repair.

### D7. Git questions are read-only and bounded

The guard asks git with `GIT_OPTIONAL_LOCKS=0` and only commands that
change nothing: `rev-parse`, `for-each-ref`, `diff --name-only`, `apply
--numstat`, `mailinfo`, `stash show --include-untracked --name-only`,
`clean -n`, `config --get`. It unsets `GIT_DIR`, `GIT_WORK_TREE` and
`GIT_INDEX_FILE` from its own environment first: a git hook in a linked
worktree passes an absolute `GIT_DIR`, and RESHER's fixtures once wrote
into the real repository through it. A question that fails is a path the
guard cannot know (D6).

### D8. Deny patterns are ERE on both sides and never echoed

`readonly_deny:` patterns are POSIX extended regular expressions, so the
hook (awk) and the step (`grep -E` over the diff's added lines) read the
same dialect; an Elixir `Regex` would need translation with no guarantee
of equal meaning. A refusal names the reason, the path and the line,
never the matched text: a clean-room fingerprint printed into a
transcript or a gate log spreads what the pattern exists to keep out.

### D9. The built-in paths

`.claude/settings.json` and `.claude/settings.local.json` name the hooks
and the permissions; the git directory holds `config`, `hooks/` and the
export; the guard's own directory holds its code. Writing any of them
switches the guard off for the session without a commit, so no
`readonly:` setting is needed to hold them. Removing a `*.lock` file is
exempt: a stale `index.lock` is the most common git repair an agent
makes. `.gatehouse.exs` is not built in for a repository with no
`readonly:` (Lagrange today): it protects nothing there. Once either the
tree or the base holds a glob, the file that holds the list is protected
whatever the globs name, and no allow entry lifts it (`FR-1226/S5`). A
list kept in a file that is itself editable would unprotect itself when
emptied; the list lives in `.gatehouse.exs`, and the base's copy keeps
the union non-empty on a branch that empties the tree's. A person
changes the list by a commit in a terminal.

### D10. Every Claude Code session is guarded

The guard does not tell the orchestrator's main session from a
subagent: both are agents, and the person's path is the terminal. A
platform command that lands or approves (a Mix task) is opaque to the
guard, so the orchestrator's landing is unchanged; a literal `git merge`
of a branch that changes a protected path is refused with the repair.

### D11. An approval commit is judged by its shape

`mix gatehouse.openspec.approve` turns `proposed/contract.yaml` into
`contract.yaml` and sets the `status:` line of `.openspec.yaml`, for one
change or several in one commit (`git add -A -- dirs`). A product that
protects those files would block every branch that carries an approval.
RESHER passes a path changed only by commits with `Approved-By:` and
untouched since, but only for a commit inside one change directory,
which blocked a person's approval that narrowed two changes at once.

The platform rule (`FR-1232`): a commit counts as an approval when its
message holds `Approved-By: person`, `orchestrator` or `runner` (the
three values the approve task writes), all its files lie under
`openspec/changes/<name>/` for any number of names, and each protected
path in it is either a `.openspec.yaml` whose diff changes only the
`status:` line, or a `contract.yaml` whose blob equals the blob of the
`proposed/contract.yaml` the same commit deletes. A protected path
passes when every commit between the base and HEAD that touches it is an
approval and neither a later commit nor the working tree touches it.

The trailer alone is not trusted (`FR-1177` trusts no marker): an agent
can write any message, so the shape check is what makes a forged
approval change nothing an approval would not. What remains is an agent
that runs the approve task's shape by hand: it can only approve a
proposed contract as written, and `FR-1177` still judges whether the
status it sets is one the approval rule allows. The write guard asks the
same question of the commits a `git merge` or `cherry-pick` brings
(`FR-1228`), so the orchestrator's merge of a lane holding an approval
passes.

Alternatives: trust the trailer (rejected: an agent forges it); a list
of approval commit ids kept by the approve task (rejected: another file
to protect, and lost on a rebase); RESHER's one-directory limit
(rejected: the platform approves several changes per commit).

## Reuse record

- `Gatehouse.Readonly` (globs from tree and base), `Gatehouse.Glob`
  (grammar, extended with an ERE form), `Gatehouse.Base` (base ref and
  blob), `Gatehouse.Actor`, `Gatehouse.Config`: adopted.
- `Gatehouse.OpenSpec.HooksCheck`: its settings discovery and bounded
  runner are adopted for the guard's tests; its corpus is extended.
- `contract-guard.sh` and `actor-env.sh`: the hook shape (jq over the
  input, exit 2 with a message) is adopted; the scripts stay.
- `precommit.sh`'s `-C` resolution (`FR-1050`): the same rule, applied
  in the awk to every git invocation.
- RESHER's `protected_paths.sh`, `shell_writes.awk`,
  `write_gaps_test.sh`: ported (D2).
- RESHER's approved-only rule (`tools/gates/readonly.ex`): adopted with
  several change directories per commit and the shape check (D11).
- `Gatehouse.OpenSpec.Approve`'s trailers: read, not changed.
- `verification/FR-1139`'s command-position matching: not adopted; it is
  not built, and the ported parser already finds command positions.
- `verification/FR-1155`'s hook: not adopted; it reads a token table,
  not paths.

## Risks / Trade-offs

- [A 1700-line awk is outside the complexity ceilings and hard to
  review] → every behaviour has a corpus case and a fault injection
  (tasks), and the corpus runs under each awk dialect the host has.
- [A false refusal costs a session several calls] → `hooks.check` runs
  the read-only corpus with the guard; refusals carry the `write guard:`
  prefix for the friction report.
- [About 50 ms on each tool call] → measured in task 2.4 and recorded in
  `docs/agents/measurements.md`; the corpus test fails a case over 2 s.
- [A stale list after a person's change to `readonly:`] → it keeps
  what it held, and the context line names the refresh.
- [Writes through an opaque program] → the `readonly` step at the
  commit, unchanged.

## Migration Plan

Lagrange: nothing to migrate; the built-in paths are guarded once the
plugin updates. RESHER, in its own repository after this lands: move
`config/readonly_paths.txt` into `readonly:` as globs, and its
exceptions into `readonly_allow:` with reasons, then remove
`protected_paths.sh` and `shell_writes.awk` from its settings. Rollback:
remove the `hooks.json` entry and the layer's entry; the step is
unaffected.

## Open Questions

- Should an answer to a question (`verification/FR-1139`) grant one
  refused write, so the orchestrator runs it after a person's yes?
  Options: a follow-up change once `FR-1139` is built (recommended: it
  keeps this change independent of unbuilt code); or a dependency on it
  now. Neither changes the specs here.
- Which `Approved-By:` values make an approval commit (D11)? Options:
  `person` and `orchestrator` only, as RESHER reads them; or all three
  the approve task writes, `runner` too (recommended: the loop's runner
  approves under its own rule, and the shape check, not the value, is
  what an agent cannot forge into a wider change).
- Should Lagrange set its own `readonly:` (for example `openspec/specs/**`
  and change contracts)? Recommended: a separate change, since the
  `readonly` step would then grade Lagrange lanes that archive specs.
