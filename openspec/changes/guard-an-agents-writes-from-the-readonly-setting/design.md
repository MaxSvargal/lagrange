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
merge, whether an agent types it or a landing command runs it, is
judged by the one authorship predicate (D12): it passes when the
commits it brings authored nothing on a protected path, and is refused
with the repair otherwise.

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
status it sets is one the approval rule allows. The approval shape is
one of the three cases of the authorship predicate (D12), which the
step, the guard and the landing command share.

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

## Amendment 2026-11-18 (rules and gates review)

### Grounding

Checked on this tree at `56e74905a`:

- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`
  registers `protected-paths.sh` under `PreToolUse` for `Bash`. That
  script (37 lines) runs `mix gatehouse.openspec.protected_paths` on
  every call (line 31), backed by `Gatehouse.OpenSpec.ProtectedPaths`
  with `Words` and `Writers` (625 lines), and lets the command through on
  any problem of its own (lines 12 to 18). It is `verification/FR-1209`.
  The context of this change said Lagrange ships no such hook; it does,
  so the write guard must replace it, not stand beside it.
- `contract-guard.sh` (19 lines) refuses `Write` and `Edit` of a
  change's `contract.yaml` (`testing/FR-1035`). It is registered in this
  repository's `.claude/settings.json` (lines 11 to 19), not in the
  plugin's `hooks.json`, so no product runs it.
- `Gatehouse.Readonly.check/4` (`packages/gatehouse/lib/gatehouse/readonly.ex:44-57`)
  grades every changed path against the base; nothing asks who authored
  the commits that changed it.
- `Gatehouse.Base.person_commit/3` (`base.ex:411-436`) reads a person
  commit from trailers alone ("Trailers are all the proof there is").
  `know-who-drives-the-loop` binds it to a signature; this change only
  calls it.
- A caller-set `GATEHOUSE_BASE` moves the diff base (`base.ex:27-47`), so
  `GATEHOUSE_BASE=HEAD git commit` empties `readonly`, `task_ledger` and
  `test_integrity`. `GATEHOUSE_MIRROR_AHEAD_OK=1` (`base.ex:204`) and
  `LAGRANGE_PERSON` (`lagrange_loop/lib/lagrange/loop/orchestrator.ex:20-23`)
  are caller-set too. FR-1229 guarded only `GATEHOUSE_ACTOR`.
- The rules review (F17) found RESHER's text-matching hook turns every
  `git merge X` into `git diff HEAD...X` and refuses when any path in it
  is protected, so main into a land branch and a land branch carrying
  approvals into main both need a person, while RESHER's own commit-time
  rule passes both. The rule is about authorship (Principle X), not about
  which process writes the bytes. D10 as approved made a landing command
  "opaque to the guard", a bypass by design that works only where the
  landing task exists.

### D12. One authorship predicate for the step, the guard and the lander

`Gatehouse.Readonly.authored_by_agent?(root, range, path)`
(`verification/FR-1310`) is the one answer to "did an agent author this
protected path in this range". A commit that touches the path authored
nothing when it is:

- (a) reachable from the base ref's upstream on the remote that upstream
  names (`Gatehouse.Base.mirror/2` reads it: `server/main` in Lagrange).
  Not any `refs/remotes/*`: lanes pushed by `mix gatehouse.lane.push`
  sit on the same remote under other names, and RESHER's "published on
  any remote" query is too weak;
- (b) an approval commit by shape (`verification/FR-1232`);
- (c) a person commit (`Gatehouse.Base.person_commit/3`).

A merge commit in the range is an agent's edit of the path when its blob
there differs from what `git merge-tree --write-tree P1 P2` gives for its
parents, or when that automatic merge conflicts there: a conflict
resolution on a protected path stays an agent edit. Uncommitted edits of
the path are always an agent's while an agent runs the step.

Callers:

- the `readonly` step judges `fork..HEAD` per finding before it reports
  one, which replaces the approval-only pass of D11;
- the write guard, for a `merge`, `cherry-pick`, `rebase`, or a
  `checkout`, `switch`, `reset` or `restore` from a commit, judges
  `HEAD..TARGET` through `mix gatehouse.readonly --authored` (D13);
- the landing command (`land-every-lane-through-one-queue`) judges each
  branch before it merges it.

Alternatives: the RESHER rule (paths equal to base dropped, paths
changed only by approvals dropped) as the platform rule (rejected: it
has no case (a) or (c), so a main-into-lane merge with a person's spec
edit still blocks); a second implementation in awk for the guard
(rejected: two copies of one rule drift, the defect F1 names).

Requires git 2.38 or newer for `merge-tree --write-tree`
(this machine: 2.50.1). The predicate refuses to answer, and the caller
fails closed, on an older git.

### D13. The guard asks Mix only for an invocation that brings commits

D1 stands for every call that brings no commits: the awk decides, no
BEAM starts. A git invocation that brings commits is rare (merges,
rebases, branch moves) and the predicate needs the commit graph, the
approval shapes and the merge-tree check, which only the Elixir side
has. The guard then runs `mix gatehouse.readonly --authored HEAD..TARGET
PATH...` for the protected paths the invocation would change, within the
hook's bound, and refuses when the command fails, times out or answers
yes. A refusal names the path, the commit and the repair (a person runs
the merge in a terminal, or the agent's commit becomes a Spec Change
Request). Cost: one Mix start per merge-like command, seconds on a
loaded host (D1's measurement), against about 50 ms on every other call.

### D14. The guard replaces `protected-paths.sh` and `contract-guard.sh`

The plugin keeps one path hook (`verification/FR-1311`). Deleted:
`protected-paths.sh`, `Gatehouse.OpenSpec.ProtectedPaths` with `Words`
and `Writers`, `mix gatehouse.openspec.protected_paths`,
`protected_paths_hook_test.exs` (its cases move into the write guard's
table), `contract-guard.sh`, `contract_guard_test.exs` and the
`PreToolUse` entry of this repository's `.claude/settings.json`.
`verification/FR-1209` is removed. `testing/FR-1035` keeps its contract
rule, now enforced by the guard under the checkout's `readonly:`, which
`fold-the-gate-changes-and-enforce-the-stated-rules` sets for
`openspec/changes/*/contract.yaml` in Lagrange's own `.gatehouse.exs`.
The approved Non-Goal "Folding `contract-guard.sh` into the write guard"
is dropped, and "Adding a `readonly:` setting to Lagrange's own
`.gatehouse.exs`" belongs to that change.

### D15. Marked variables are refused at the shell

`declare-gatehouse-settings-in-one-schema` owns the one table of
environment overrides and marks which of them an agent may not set. This
change does not list them: `mix gatehouse.readonly --export` writes one
`env<TAB>NAME` row per marked name, and the awk refuses an assignment or
export of one (`verification/FR-1229`), as it refuses `GATEHOUSE_ACTOR`.
Unsetting a marked variable passes, since it only drops an override;
unsetting `GATEHOUSE_ACTOR` stays refused, since it fails open today.
`know-who-drives-the-loop` adds the reader side: `Gatehouse.Config.env/1`
ignores a marked variable for an agent or runner actor, so a variable
that reaches a process another way changes nothing either.

### D16. `readonly_deny:` stays the product's fingerprint list

A product's clean-room fingerprints are `readonly_deny:` entries
(`verification/FR-1230`, design D8); the key is declared in the settings
schema of `declare-gatehouse-settings-in-one-schema` with the other
read-only keys. No product hook or product list is needed beside it.

### Enforcement

- D12: `readonly_authorship_test.exs` runs the predicate and the step on
  fixture repositories with a bare `server` remote; the step's run
  function calls the predicate, and a test fails when
  `Gatehouse.Readonly` grades a finding without it.
- D13: `write_guard_git_test.exs` runs the hook through a port; FR-1231/S5
  (no `erl` on `PATH`) still passes for calls that bring no commits.
- D14: `claude_plugin_test.exs` reads `hooks.json`, the scripts
  directory, the task list and this repository's settings.
- D15: `write_guard_shell_test.exs` reads the export's `env` rows.

### Forward review (amendment)

#### Related changes

- `fold-the-gate-changes-and-enforce-the-stated-rules`: sets Lagrange's
  `readonly:` so the guard protects contracts here; depended on.
- `declare-gatehouse-settings-in-one-schema`: owns the variable table and
  the keys `readonly:`, `readonly_allow:`, `readonly_deny:`; depended on.
- `know-who-drives-the-loop`: binds the actor and the person commit this
  change's predicate calls; it depends on this change.
- `land-every-lane-through-one-queue`: the landing command that calls the
  predicate; it depends on this change.
- `run-every-agent-guard-from-one-hook-entry`: dispatches the guard from
  one hook entry later; it only calls the guard.

#### Options

One-way door: the predicate is the security boundary of every read-only
path in every product. Criteria in order: one implementation, no false
pass on an agent's edit, no person needed for a published merge.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Elixir predicate, guard calls Mix for merge-like commands (chosen) | one module, one task flag | one Mix start per merge | seconds per merge on a loaded host | about 250 |
| Predicate in awk and Elixir | two copies | two copies drift | the drift F1 names | about 450 |
| Extend RESHER's rule (approval and base-equal only) | small | none | person and published merges still blocked | about 120 |

Switch if: a merge-like command's hook time passes 10 s p90 in
`docs/agents/measurements.md`, then move the predicate behind the
resident dispatcher of `run-every-agent-guard-from-one-hook-entry`.

#### Load and time budget

The step's predicate reads `git log` for each finding's path only, so a
diff with no protected path costs nothing more. A merge-like command
pays one Mix start (D1: 3.7 to 11.2 s at load 103) plus one
`merge-tree`; every other call is unchanged.

#### Complexity

O(commits in range x protected paths found), with one `git log --
PATH` per path and one `merge-tree` per merge commit.

#### Resource bounds

The predicate starts git processes only, one at a time; the guard's Mix
call is bounded by the hook timeout and leaves no file behind.

#### Recursion and re-entry

The predicate runs no hook and commits nothing. The guard's Mix call
runs with `GATEHOUSE_IN_HOOK=1`, so the session hooks do not run it again.

#### Failure and degraded mode

No git 2.38, no Mix, or a timeout: the guard refuses the merge-like
command naming the cause and the terminal route; the step reports the
error and blocks an agent.

#### Security and tenancy

The trust boundary moves from "which command wrote it" to "who authored
the commits"; case (a) trusts only the configured upstream; case (c)
trusts what `know-who-drives-the-loop` signs.

#### Public interface

New: `Gatehouse.Readonly.authored_by_agent?/3` and `mix
gatehouse.readonly --authored`. Removed: `mix
gatehouse.openspec.protected_paths`, `protected-paths.sh`,
`contract-guard.sh`.

#### Observability

Each refusal starts `write guard:` and names the commit; the friction
ledger counts them. A landing train that needs a person shows as a
refusal naming case (a), (b) or (c) missing.

#### Second and third step

The resident dispatcher of `run-every-agent-guard-from-one-hook-entry`
can call the predicate without a Mix start. RESHER then deletes its
`protected_paths.sh`, `shell_writes.awk` and `config/readonly_paths.txt`.
