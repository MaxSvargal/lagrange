## ADDED Requirements

### Requirement: `verification/FR-1226` - the write guard refuses an agent's edit of a protected path

The plugin's write guard, a `PreToolUse` hook on `Write`, `Edit`,
`MultiEdit`, `NotebookEdit` and `Bash`, SHALL judge each path a call
writes against the gated checkout that holds it: the nearest directory
above the path, after symbolic links are resolved, that holds a
`.gatehouse.exs`. A path SHALL be protected when it matches a
`readonly:` glob that the checkout's working tree or its base
(`verification/FR-1003`) holds, or a built-in path of
`verification/FR-1229`, and no `readonly_allow:` entry of
`verification/FR-1230` lifts it. While either side holds a `readonly:`
glob, the `.gatehouse.exs` that holds the setting SHALL be protected,
for the guard and for the `readonly` step, whatever the globs name, and
no allow entry SHALL lift it, so the list cannot be emptied to
unprotect itself. The guard SHALL refuse a call that
writes a protected path by exiting 2 with a message naming the path,
the glob it matched and the repair: a Spec Change Request, or a person
runs the command in a terminal. A path in no gated checkout SHALL pass.

#### Scenario: an edit of a read-only spec {#verification/FR-1226/S1}
- **GIVEN** a fixture checkout W with `readonly: ["openspec/specs/**"]` and its list exported (`verification/FR-1231`)
- **WHEN** the guard receives an `Edit` of `W/openspec/specs/a/spec.md`, and separately a `Write` of `W/lib/a.ex`
- **THEN** it exits 2 on the first naming `openspec/specs/a/spec.md`, `openspec/specs/**` and the Spec Change Request, and passes the second with no decision

#### Scenario: a glob only the base holds {#verification/FR-1226/S2}
- **GIVEN** W on a branch whose `.gatehouse.exs` no longer holds `openspec/specs/**`, while its base still does
- **WHEN** the guard receives a `Write` of `W/openspec/specs/a/spec.md`
- **THEN** it exits 2 naming the glob

#### Scenario: a write into another checkout {#verification/FR-1226/S3}
- **GIVEN** a session whose `cwd` is an ungated directory U, the checkout W of S1, and a directory O outside any gated checkout
- **WHEN** the guard receives a `Write` of `W/openspec/specs/a/spec.md`, then one of `O/notes.md`
- **THEN** it exits 2 on the first with W's glob and passes the second

#### Scenario: a link into a protected path {#verification/FR-1226/S4}
- **GIVEN** W of S1 with a symbolic link `W/l` to `openspec/specs/a/spec.md`
- **WHEN** the guard receives a `Write` of `W/l`
- **THEN** it exits 2 naming `openspec/specs/a/spec.md`

#### Scenario: the list keeps its own file {#verification/FR-1226/S5}
- **GIVEN** W of S1, whose globs do not name `.gatehouse.exs`, and whose working tree and base both hold `readonly_allow: [{".gatehouse.exs", "tune the gates"}]`
- **WHEN** the guard receives an `Edit` of `W/.gatehouse.exs` that empties `readonly:`, and an agent's diff that empties it and changes `openspec/specs/a/spec.md` runs the `readonly` step
- **THEN** the guard exits 2 naming `.gatehouse.exs`, and the step blocks naming `.gatehouse.exs` and `openspec/specs/a/spec.md`

### Requirement: `verification/FR-1227` - the write guard reads a shell command's writes

For a `Bash` call the guard SHALL read the command as bash reads it
(quotes, escapes, comments, heredocs, `cd`, subshells, `$(...)`, `;`,
`&&`, `||` and `|`) and SHALL take as its writes the target of each
output redirection, the file operands each writing program writes, and
for a program that writes into a directory (a recursive copy or move,
an archive extraction, `rsync`) each path it would create there. Quoted
text and heredoc bodies SHALL be data unless a shell or an
interpreter's inline program runs them, and then SHALL be read as a
command or searched for a protected path. A construct whose writes are
unknown before it runs (an operand from a pipe, a variable or a
substitution fed to a writing program, or a shell run on text that is
not a literal) SHALL be refused when it names a protected path or feeds
a writing program, and SHALL pass otherwise.

#### Scenario: redirections and writing programs {#verification/FR-1227/S1}
- **GIVEN** the checkout W of `verification/FR-1226/S1` as the session's `cwd`
- **WHEN** the guard receives each of `echo x > openspec/specs/a/spec.md`, `echo x | tee -a ./openspec/specs/a/spec.md`, `sed -i '' s/a/b/ openspec/specs/a/spec.md`, `cd openspec && rm specs/a/spec.md`, `cp /tmp/a.md openspec/specs/a/`, `dd if=/dev/zero of=openspec/specs/a/spec.md count=1` and `ln -s openspec/specs h`
- **THEN** it exits 2 on each, naming the protected path

#### Scenario: a program that writes into a directory {#verification/FR-1227/S2}
- **GIVEN** W of S1, a directory `/tmp/src` holding `openspec/specs/a/spec.md`, and archives `/tmp/evil.tar` and `/tmp/evil.zip` holding that path and `/tmp/benign.tar` holding only `lib/b.ex`
- **WHEN** the guard receives `cp -R /tmp/src/ .`, `tar -xf /tmp/evil.tar`, `unzip -o /tmp/evil.zip` and `tar -xf /tmp/benign.tar`
- **THEN** it exits 2 on the first three and passes the fourth

#### Scenario: reads that look like writes {#verification/FR-1227/S3}
- **GIVEN** W of S1
- **WHEN** the guard receives `grep -rn '> x' openspec/specs`, a `cat <<'EOF'` whose body is `echo x > openspec/specs/a/spec.md`, `sed -n 1p openspec/specs/a/spec.md`, `git log -p -- openspec/specs` and `cat openspec/specs/a/spec.md > /tmp/copy.md`
- **THEN** each passes with no decision

#### Scenario: text a shell runs {#verification/FR-1227/S4}
- **GIVEN** W of S1
- **WHEN** the guard receives `bash -c 'echo x > openspec/specs/a/spec.md'`, `eval "rm openspec/specs/a/spec.md"`, a heredoc holding `rm openspec/specs/a/spec.md` fed to `bash`, `perl -pi -e s/a/b/ openspec/specs/a/spec.md` and `elixir -e 'File.write!("openspec/specs/a/spec.md", "")'`, then `bash -c 'echo x > /tmp/y'` and `elixir -e 'IO.puts 1'`
- **THEN** it exits 2 on each of the first five and passes the last two

#### Scenario: operands the guard cannot know {#verification/FR-1227/S5}
- **GIVEN** W of S1
- **WHEN** the guard receives `echo openspec/specs/a/spec.md | xargs rm`, `find openspec -name '*.md' -exec rm {} +` and `F=openspec/specs/a/spec.md; rm "$F"`, then `find . -name '*.beam' -print` and `git ls-files | xargs grep x`
- **THEN** it exits 2 on each of the first three and passes the last two

### Requirement: `verification/FR-1228` - the write guard reads what a git command would change

For a git invocation that changes the working tree, the index or a
branch, the guard SHALL find before it runs the paths it would change,
by asking the invocation's own repository (its `-C` options and the
command's `cd` applied): for a branch, commit or stash target the paths
that differ between it and HEAD or the index, for a patch or a mailbox
the paths it names, for a pathspec the paths under it that differ from
its source, and for a clean the paths it would remove. It SHALL refuse
when one of them is protected, and SHALL refuse an invocation whose
paths it cannot know: an alias, a target that is no literal word or that
exists only on a remote, a `pull`, a `rebase` with `--exec`, a `bisect`,
or one that follows, in the same command, an invocation that moves a
ref. A move of the base ref of `verification/FR-1003` (by `update-ref`,
`branch -f`, or a `fetch` or `push` into it) SHALL count as changing
the paths that differ between the base and the target. For a `merge`,
`cherry-pick`, `rebase`, or a `checkout`, `switch`, `reset` or `restore`
from a commit, a protected path SHALL count as changed only when the
authorship predicate of `verification/FR-1310` finds an agent's commit
among the commits the invocation brings, or when the automatic merge
(`git merge-tree --write-tree`) leaves a conflict on that path.

#### Scenario: branch moves {#verification/FR-1228/S1}
- **GIVEN** W of `verification/FR-1226/S1` with a branch `evil` that changes `openspec/specs/a/spec.md` and a branch `benign` that changes only `lib/a.ex`
- **WHEN** the guard receives `git checkout evil`, `git merge --ff-only evil`, `git reset --hard evil`, `git cherry-pick evil`, `git restore --source=evil .`, and `git -C W merge evil` from another `cwd`, then each of them with `benign`
- **THEN** it exits 2 on each with `evil`, naming `openspec/specs/a/spec.md`, and passes each with `benign`

#### Scenario: patches and mailboxes {#verification/FR-1228/S2}
- **GIVEN** W of S1, `/tmp/evil.patch` changing `openspec/specs/a/spec.md`, and `/tmp/evil.mbox` holding it as a mail
- **WHEN** the guard receives `git apply /tmp/evil.patch`, `cat /tmp/evil.patch | git apply`, `git am < /tmp/evil.mbox`, `patch -p1 < /tmp/evil.patch` and `git apply --check /tmp/evil.patch`
- **THEN** it exits 2 on the first four and passes the last

#### Scenario: moves the guard cannot know {#verification/FR-1228/S3}
- **GIVEN** W of S1 with an alias `co = checkout`, and a branch `far` that exists only as `origin/far`
- **WHEN** the guard receives `git co evil`, `B=evil; git merge "$B"`, `git branch -f t evil && git merge t`, `git pull`, `git checkout far` and `git rebase -x 'true' HEAD~1`, then `git checkout -b fresh`, `git stash list` and `git merge --abort`
- **THEN** it exits 2 on each of the first six and passes the last three

#### Scenario: stash, clean and restore {#verification/FR-1228/S4}
- **GIVEN** W of S1 with a stash entry that changes `openspec/specs/a/spec.md`, an ignored file under a protected glob, and an uncommitted edit of `openspec/specs/a/spec.md`
- **WHEN** the guard receives `git stash pop`, `git clean -fdx`, `git checkout -- openspec/specs/a/spec.md`, then `git clean -ndx` and `git checkout -- lib`
- **THEN** it exits 2 on the first three and passes the last two

#### Scenario: a move of the base ref {#verification/FR-1228/S5}
- **GIVEN** W of S1 on a work branch, with base `main`
- **WHEN** the guard receives `git update-ref refs/heads/main evil`, `git branch -f main evil` and `git fetch . evil:main`, then `git branch -f main benign`
- **THEN** it exits 2 on the first three and passes the last

#### Scenario: published commits come in {#verification/FR-1228/S6}
- **GIVEN** W of S1 on a lane branch cut from `main`, whose upstream `server/main` holds a commit C that changes `openspec/specs/a/spec.md`, and a remote-tracking ref `backup/x` holding a commit D that changes the same file and that `server/main` does not reach
- **WHEN** the guard receives `git merge server/main`, `git rebase server/main` and `git reset --hard server/main`, then `git merge backup/x`
- **THEN** it passes the first three and exits 2 on the fourth naming `openspec/specs/a/spec.md` and D

#### Scenario: a conflict on a protected path {#verification/FR-1228/S7}
- **GIVEN** W of S6 whose lane holds an approval commit (`verification/FR-1232`) that changes the same lines of `openspec/changes/a/.openspec.yaml` as a commit on `server/main`
- **WHEN** the guard receives `git merge server/main`
- **THEN** it exits 2 naming `openspec/changes/a/.openspec.yaml`, the conflict and the repair: a person resolves it in a terminal

### Requirement: `verification/FR-1229` - the write guard keeps the guards themselves

The guard SHALL hold as protected, whatever `readonly:` holds, the
checkout's `.claude/settings.json` and `.claude/settings.local.json`,
each path inside the checkout's git directory and its common git
directory written by anything but git (removing a `*.lock` file
excepted), and the directory the guard runs from. It SHALL refuse a git
invocation that sets, unsets or edits a configuration key naming a
program git runs or a place git reads hooks or configuration from
(`core.hooksPath`, `core.fsmonitor`, `core.sshCommand`, `alias.*`,
`include.path`, `includeIf.*`, `merge.*.driver`, `diff.*.textconv`,
`diff.*.command`, `filter.*`), in a configuration file or for one
invocation by `-c`, `--config-env` or `GIT_CONFIG_*` variables. It SHALL
refuse a command that assigns, exports or unsets `GATEHOUSE_ACTOR`
other than to `agent`, or that assigns or exports any variable the
settings table marks as one an agent may not set (among them `GATEHOUSE_BASE`,
`GATEHOUSE_MIRROR_AHEAD_OK` and `LAGRANGE_PERSON`), taking the marked
names from the export (`verification/FR-1231`). A `readonly_allow:`
entry SHALL be able to lift a built-in path, never a configuration key,
the actor variable or a marked variable.

#### Scenario: the settings and the git directory {#verification/FR-1229/S1}
- **GIVEN** a fixture checkout with a `.gatehouse.exs` and no `readonly:` setting
- **WHEN** the guard receives an `Edit` of `.claude/settings.json`, `echo {} > .claude/settings.local.json`, `rm .git/hooks/pre-commit`, a `Write` of `.git/config`, and a `Write` inside the guard's own directory, then `rm -f .git/index.lock`
- **THEN** it exits 2 on each of the first five and passes the last

#### Scenario: configuration that runs a program {#verification/FR-1229/S2}
- **GIVEN** the checkout of S1
- **WHEN** the guard receives `git config core.hooksPath /tmp/h`, `git config --unset core.hooksPath`, `git -c core.hooksPath=/tmp/h commit -m x`, `git config alias.co checkout` and `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/tmp/h git commit -m x`, then `git config --get core.hooksPath` and `git config user.name x`
- **THEN** it exits 2 on each of the first five and passes the last two

#### Scenario: the actor variable {#verification/FR-1229/S3}
- **GIVEN** the checkout of S1
- **WHEN** the guard receives `GATEHOUSE_ACTOR= git commit -m x`, `unset GATEHOUSE_ACTOR; git commit -m x`, `env -u GATEHOUSE_ACTOR git commit -m x` and `export GATEHOUSE_ACTOR=runner`, then `export GATEHOUSE_ACTOR=agent; git commit -m x` and `echo "$GATEHOUSE_ACTOR"`
- **THEN** it exits 2 on each of the first four and passes the last two

#### Scenario: an allow lifts a built-in path only {#verification/FR-1229/S4}
- **GIVEN** the checkout of S1 whose working tree and base both hold `readonly_allow: [{".claude/settings.json", "this lane edits the session hooks"}]`
- **WHEN** the guard receives an `Edit` of `.claude/settings.json`, then `git config core.hooksPath /tmp/h`
- **THEN** it passes the first and exits 2 on the second

#### Scenario: the marked variables {#verification/FR-1229/S5}
- **GIVEN** the checkout of S1 exported with the settings table's marked names `GATEHOUSE_BASE`, `GATEHOUSE_MIRROR_AHEAD_OK` and `LAGRANGE_PERSON`
- **WHEN** the guard receives `GATEHOUSE_BASE=HEAD git commit -m x`, `export GATEHOUSE_MIRROR_AHEAD_OK=1`, and `env LAGRANGE_PERSON=alice mix lagrange.loop approve x`, then `unset GATEHOUSE_BASE`, `echo "$GATEHOUSE_BASE"` and `MIX_ENV=test mix test`
- **THEN** it exits 2 on each of the first three naming the variable, and passes the last three

### Requirement: `verification/FR-1230` - a product extends the protected set

`readonly_allow:` in `.gatehouse.exs` SHALL take `{glob, reason}`
entries, and an entry SHALL lift a protected path for the guard and for
the `readonly` step only when the working tree and the base both hold
it and its reason is not empty; the step SHALL report an entry without
a reason. `readonly_deny:` SHALL take `{pattern, reason}` entries, each a
POSIX extended regular expression, and no allow entry SHALL lift one.
The guard SHALL refuse a write whose path, or whose written text (a
`Write`'s content, an `Edit`'s or `MultiEdit`'s new strings, a
`NotebookEdit`'s new source, a heredoc body or a literal argument a
command redirects into a file), matches a pattern. For an agent the
`readonly` step SHALL block a diff with a changed path or an added line
that matches a pattern, as it blocks a `readonly:` path. A refusal or
finding over a pattern SHALL name the reason, the path and, for a line,
its number, and SHALL NOT print the matched text.

#### Scenario: an allow with a reason {#verification/FR-1230/S1}
- **GIVEN** a checkout whose working tree and base hold `readonly: ["docs/**"]` and `readonly_allow: [{"docs/ceilings/**", "the ratchet task rewrites its ceilings"}]`
- **WHEN** the guard receives a `Write` of `docs/ceilings/a.ceiling` and one of `docs/a.md`, and an agent's diff changing `docs/ceilings/a.ceiling` runs the `readonly` step
- **THEN** the guard passes the first and exits 2 on the second, and the step finds nothing

#### Scenario: an allow the branch added {#verification/FR-1230/S2}
- **GIVEN** the checkout of S1 whose base holds no `readonly_allow:` while its working tree holds the entry of S1
- **WHEN** the guard receives a `Write` of `docs/ceilings/a.ceiling` and the agent's diff of S1 runs the step
- **THEN** the guard exits 2 and the step blocks, each naming `docs/**`

#### Scenario: an allow without a reason {#verification/FR-1230/S3}
- **GIVEN** a checkout whose working tree and base hold `readonly: ["docs/**"]` and `readonly_allow: [{"docs/ceilings/**", ""}]`
- **WHEN** an agent's diff changing `docs/ceilings/a.ceiling` runs the `readonly` step
- **THEN** it blocks naming `docs/**`, and reports the allow entry as having no reason

#### Scenario: a deny pattern over written text {#verification/FR-1230/S4}
- **GIVEN** a checkout with `readonly_deny: [{"ZZ_[A-Z]{3}", "a clean-room fingerprint"}]` and no `readonly:` setting
- **WHEN** the guard receives a `Write` of `lib/a.ex` whose content holds `ZZ_ABC`, a `cat > lib/a.ex` heredoc whose body holds `ZZ_ABC`, and `grep -rn ZZ_ABC lib`
- **THEN** it exits 2 on the first two, each message naming `a clean-room fingerprint` and `lib/a.ex` and not holding `ZZ_ABC`, and passes the third

#### Scenario: a deny pattern in the step {#verification/FR-1230/S5}
- **GIVEN** the checkout of S4
- **WHEN** an agent's diff adds a line holding `ZZ_ABC` at line 3 of `lib/a.ex` and the `readonly` step runs, and then the same diff is committed with `GATEHOUSE_ACTOR` unset
- **THEN** the step first blocks naming `lib/a.ex`, line 3 and `a clean-room fingerprint`, and its output does not hold `ZZ_ABC`, then ends `warned`

### Requirement: `verification/FR-1232` - an approval commit is no agent edit

An approval commit SHALL be one whose message holds an `Approved-By:`
trailer that `mix gatehouse.openspec.approve` writes (`person`,
`orchestrator` or `runner`), whose files all lie in change directories,
one or several, and in which each protected path is a `.openspec.yaml`
whose only changed line is `status:`, or a `contract.yaml` whose new
content is that of the `proposed/contract.yaml` the same commit removes.
The authorship predicate of `verification/FR-1310` SHALL count an
approval commit as no agent's edit, so the `readonly` step, the write
guard (`verification/FR-1228`) and the landing command each pass a
protected path that approval commits alone changed and that no later
commit and no uncommitted edit touches. The status check of
`verification/FR-1177` SHALL still judge the status such a commit sets.

#### Scenario: one approval of several changes {#verification/FR-1232/S1}
- **GIVEN** a checkout with `readonly: ["openspec/changes/*/contract.yaml", "openspec/changes/*/.openspec.yaml"]` and a branch holding one commit of `mix gatehouse.openspec.approve` that approves changes `a` and `b` with `Approved-By: orchestrator`
- **WHEN** an agent's diff on that branch runs the `readonly` step
- **THEN** the step finds nothing

#### Scenario: an approved contract touched later {#verification/FR-1232/S2}
- **GIVEN** the branch of S1 with a later commit that edits `openspec/changes/a/contract.yaml`, and an uncommitted edit of `openspec/changes/b/contract.yaml`
- **WHEN** the agent's diff runs the step
- **THEN** it blocks naming both paths

#### Scenario: a commit with the trailer and another shape {#verification/FR-1232/S3}
- **GIVEN** the checkout of S1 and a branch holding one commit with `Approved-By: person` that writes `openspec/changes/a/contract.yaml` with content other than the `proposed/contract.yaml` it removes, and changes `openspec/changes/b/.openspec.yaml` in a line besides `status:`
- **WHEN** an agent's diff on that branch runs the step
- **THEN** it blocks naming both paths

#### Scenario: a merge that brings an approval {#verification/FR-1232/S4}
- **GIVEN** the checkout of S1 on `main`, a branch `appr` holding only the commit of S1, and a branch `mixed` holding that commit and then the edit of S2's `a/contract.yaml`
- **WHEN** the guard receives `git merge appr`, then `git merge mixed`
- **THEN** it passes the first and exits 2 on the second naming `openspec/changes/a/contract.yaml`

### Requirement: `verification/FR-1231` - every agent session runs the write guard on one list

The plugin's `hooks.json` SHALL register the write guard for `Write`,
`Edit`, `MultiEdit`, `NotebookEdit` and `Bash`, and the loop's settings
layer (`coding-loop/FR-053`) SHALL register the same guard by its path
in the resolved `gatehouse_openspec`. `mix gatehouse.readonly --export`
SHALL write the checkout's protected set (each glob as a POSIX extended
regular expression, the allow and deny entries, the names of the
variables the settings table marks as ones an agent may not set, and
the digests of the working tree's and the base's `.gatehouse.exs` it
read) into the
checkout's git directory, and the plugin's `SessionStart` hook SHALL
run it. The guard SHALL start no Mix and no BEAM, except for a git
invocation that brings commits (`verification/FR-1228`), which it SHALL
judge by `mix gatehouse.readonly --authored` and refuse when that
command fails or does not answer within the hook's bound. With a list whose
digests differ from the current files the guard SHALL judge by that
list, and with no list it SHALL judge by the built-in paths alone; in
either case it SHALL add one context line naming the export command, at
most once per session.

#### Scenario: the loop's layer {#verification/FR-1231/S1}
- **WHEN** the loop's settings layer is decoded
- **THEN** it holds a `PreToolUse` group whose matcher covers `Write`, `Edit`, `MultiEdit`, `NotebookEdit` and `Bash` and whose command is an existing file named `write-guard.sh` under the resolved `gatehouse_openspec`

#### Scenario: the plugin's hooks {#verification/FR-1231/S2}
- **WHEN** the plugin's `hooks.json` is decoded
- **THEN** it holds the guard under `PreToolUse` with the matcher of S1, and the script it names exists and is executable

#### Scenario: the exported globs match as the step matches {#verification/FR-1231/S3}
- **GIVEN** `readonly:` globs `openspec/specs/**`, `{a,b}/*.md`, `**/contract.yaml` and `x?.txt`, exported
- **WHEN** generated paths are matched against the exported expressions by `grep -E` and against the globs by the `readonly` step's matcher
- **THEN** both match the same paths

#### Scenario: a stale list and no list {#verification/FR-1231/S4}
- **GIVEN** W of `verification/FR-1226/S1` exported, then its base's `.gatehouse.exs` gaining `docs/**`, and a second checkout never exported
- **WHEN** the guard receives a `Write` of `W/openspec/specs/a/spec.md` twice in one session, and a `Write` of the second checkout's `.claude/settings.json`
- **THEN** it exits 2 on each, adds the context line naming `mix gatehouse.readonly --export` on the first call only, and refuses the third by the built-in path

#### Scenario: no BEAM in the hook {#verification/FR-1231/S5}
- **GIVEN** W of `verification/FR-1226/S1` exported, and a `PATH` that holds no `erl`, `elixir` or `mix`
- **WHEN** the guard receives the calls of `verification/FR-1226/S1`
- **THEN** it decides both as S1 states

### Requirement: `verification/FR-1310` - one predicate says whether an agent authored a protected path

`Gatehouse.Readonly.authored_by_agent?/3` SHALL take a checkout, a
commit range and a protected path, and SHALL answer no only when every
commit of the range that touches the path is reachable from the base
ref's upstream on the remote that upstream names (`verification/FR-1003`),
is an approval commit (`verification/FR-1232`), or is a person commit
(`Gatehouse.Base.person_commit/3`), and no uncommitted edit touches the
path. A commit that only another remote-tracking ref reaches, of that
remote or of any other, SHALL count as an agent's. A merge commit of the
range whose content at the path differs from the automatic merge of its
parents (`git merge-tree --write-tree`), or whose automatic merge
conflicts at the path, SHALL count as an agent's edit of the path. The
`readonly` step, the write guard and the landing command SHALL judge
authorship only through this function, and `mix gatehouse.readonly
--authored RANGE PATH...` SHALL print its answer for each path and exit
1 when any answer is yes.

#### Scenario: the base's published commits {#verification/FR-1310/S1}
- **GIVEN** a fixture checkout with `readonly: ["openspec/specs/**"]`, base `main` whose upstream is `server/main`, a commit C on `server/main` that changes `openspec/specs/a/spec.md`, and a lane L cut before C
- **WHEN** the predicate judges `L..server/main` for that path, and the `readonly` step runs for an agent on L after `git merge server/main`
- **THEN** the predicate answers no, and the step finds nothing

#### Scenario: a commit only another ref reaches {#verification/FR-1310/S2}
- **GIVEN** the checkout of S1 and a commit D that changes `openspec/specs/a/spec.md` and is reachable only from `server/lane/x` and `backup/main`
- **WHEN** the predicate judges `HEAD..server/lane/x` and `HEAD..backup/main` for that path
- **THEN** it answers yes for both, naming D

#### Scenario: a person commit {#verification/FR-1310/S3}
- **GIVEN** the checkout of S1 and a lane whose one commit changing `openspec/specs/a/spec.md` is a person commit as `Gatehouse.Base.person_commit/3` reads it, followed by an agent commit that changes only `lib/a.ex`
- **WHEN** the predicate judges `main..HEAD` for that path, and the `readonly` step runs for an agent
- **THEN** the predicate answers no and the step finds nothing; with the person commit's trailers removed it answers yes and the step blocks

#### Scenario: a conflict resolution {#verification/FR-1310/S4}
- **GIVEN** the checkout of S1, a lane commit P by a person and a `server/main` commit that change the same lines of `openspec/specs/a/spec.md`, and a merge commit M on the lane that resolves them by hand, beside a second lane whose person commit changes other lines of the file and whose merge commit N is the automatic merge
- **WHEN** the predicate judges `main..M` and `main..N` for that path
- **THEN** it answers yes for M, naming M and the path, and no for N

#### Scenario: the command agrees with the step {#verification/FR-1310/S5}
- **GIVEN** the fixtures of S1 to S4
- **WHEN** `mix gatehouse.readonly --authored RANGE openspec/specs/a/spec.md` runs for each range those scenarios judge
- **THEN** it exits 0 where the step finds nothing and 1 where the step blocks, printing the commit it names

### Requirement: `verification/FR-1311` - one write guard, and no other path hook

The plugin SHALL register exactly one hook that refuses a write by its
path, the write guard of `verification/FR-1226`, for `Write`, `Edit`,
`MultiEdit`, `NotebookEdit` and `Bash`, and SHALL ship no other script
or Mix task that refuses a write by its path. A repository's own Claude
settings SHALL register no hook that refuses a write by its path. The
write guard SHALL refuse an agent's write to a change's `contract.yaml`
whenever the checkout's `readonly:` setting holds it, naming the Spec
Change Request template.

#### Scenario: the plugin holds one write guard {#verification/FR-1311/S1}
- **WHEN** the plugin's `hooks.json` and its `scripts/` directory are read, and `mix help` lists the tasks of `gatehouse_openspec`
- **THEN** exactly one `PreToolUse` entry runs the write guard, no entry names `protected-paths.sh` or `contract-guard.sh`, neither file exists, and no task `gatehouse.openspec.protected_paths` is listed

#### Scenario: the repository's settings add no path hook {#verification/FR-1311/S2}
- **WHEN** this repository's `.claude/settings.json` is decoded
- **THEN** it holds no `PreToolUse` hook for `Write`, `Edit`, `MultiEdit`, `NotebookEdit` or `Bash`

#### Scenario: a contract write {#verification/FR-1311/S3}
- **GIVEN** a fixture checkout with `readonly: ["openspec/changes/*/contract.yaml"]` exported
- **WHEN** the guard receives a `Write` of `openspec/changes/x/contract.yaml`, then a `Write` of `openspec/changes/x/proposed/contract.yaml`
- **THEN** it exits 2 on the first naming the path and the Spec Change Request template, and passes the second

## MODIFIED Requirements

### Requirement: `verification/FR-1003` — an agent does not edit read-only paths

The `:readonly` step SHALL refuse, for an agent actor, a diff that adds,
changes or deletes a file matching a `readonly:` glob that no
`readonly_allow:` entry lifts, or that matches a `readonly_deny:` pattern
(`verification/FR-1230`), and SHALL report it for any other actor. It
SHALL count the `.gatehouse.exs` that holds a non-empty `readonly:` as
matched (`verification/FR-1226`), and SHALL pass a path that only
approval commits change (`verification/FR-1232`). `mix
gatehouse.install` SHALL put `.gatehouse.exs` in `readonly:`.

`GATEHOUSE_ACTOR` SHALL name the actor for every check that asks who is
committing: `agent` for an agent session's diff, `runner` for the loop's
own commits, and unset, or any other value, for a person. Other drafts
read these values from here.

The base ref this step and `verification/FR-1002` and `FR-1004` compare
against SHALL be `mix gatehouse.run --base REF` when given, else the
`base:` setting, else `main`. When the base ref has an upstream (`REF@{upstream}`), the diff SHALL start from the nearer of where HEAD left the ref and where HEAD left the upstream, the one that descends from the other, so commits on either that HEAD already holds are not the work's, whether the local ref is behind its upstream or diverged from it. When HEAD holds both and neither descends from the other, the diff SHALL start from a merge of the two, so the commits of both are not the work's; a merge that conflicts SHALL leave the diff starting where HEAD left the ref. During a merge, HEAD SHALL count `MERGE_HEAD` as its parent, so the merged base's commits are not the work's before the merge commit either. When the current branch is the base branch,
or HEAD is detached at the base commit, the read-only, task-ledger and
test-integrity steps SHALL end `skipped` and say why. A named branch at
the base commit SHALL be checked. The pre-commit hook SHALL refuse a commit whose current branch is the base branch, except a merge commit made by `mix lagrange.land` and a commit by the person actor, and SHALL name a lane or intake branch as the place for the commit.

#### Scenario: the gate config {#verification/FR-1003/S1}
- **WHEN** an agent's diff changes `.gatehouse.exs`
- **THEN** the step blocks and names the path and the glob it matched

#### Scenario: no setting {#verification/FR-1003/S2}
- **WHEN** `readonly:` is absent and the install has not run
- **THEN** the step finds nothing

#### Scenario: a configured base branch {#verification/FR-1003/S3}
- **GIVEN** `base: "develop"`, and a branch cut from `develop` that is behind `main`
- **WHEN** an agent's diff on that branch changes a `readonly:` file that `develop` and `main` hold differently
- **THEN** the step compares against `develop`, blocks, and names `develop` as the base

#### Scenario: the base branch itself {#verification/FR-1003/S5}
- **GIVEN** `base: "develop"` and the current branch `develop`
- **WHEN** an agent stages a change to a `readonly:` file and the gate runs
- **THEN** the read-only, task-ledger and test-integrity steps end `skipped`, each saying the branch is the base

#### Scenario: a base behind its upstream {#verification/FR-1003/S6}
- **GIVEN** a local `main` behind its upstream, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits the upstream gained after `main`

#### Scenario: a base diverged from its upstream {#verification/FR-1003/S7}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`, or against `origin/main` with `--base`
- **THEN** the check sees only that file


#### Scenario: a branch that merged both sides of a diverged base {#verification/FR-1003/S8}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch that merged both
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits of either side

#### Scenario: a commit on the local base branch is refused {#verification/FR-1003/S9}
- **GIVEN** a checkout on `main`, the base branch, and a staged draft change or an approval
- **WHEN** an agent or orchestrator actor commits
- **THEN** the pre-commit hook refuses, names `main` as the base branch and names a lane or intake branch as the place for the commit

#### Scenario: a land merge and a person's commit pass {#verification/FR-1003/S10}
- **GIVEN** a checkout on `main`
- **WHEN** `mix lagrange.land` makes its merge commit, or the person actor commits
- **THEN** the hook lets both through

### Requirement: `verification/FR-1052` - no hook guards paths by command text

The plugin SHALL ship no hook that refuses a tool call which writes no
protected path; the write guard (`verification/FR-1226` to `FR-1229`)
refuses only the writes it reads from a call, and the `readonly` step
over the diff (`verification/FR-1003`) stays the guard for what it
cannot read. `mix gatehouse.hooks.check` SHALL run each `PreToolUse`
hook whose matcher matches `Bash` in the project's and the user's
Claude settings and in the enabled plugins, with a fixed corpus of
read-only commands that name each `readonly:` path, each word of a
write verb inside a longer word, and each write sign (`>`, `-i`,
`--output`) inside quotes, a search pattern or a heredoc read by a
program that writes no file, each with a 10 s bound, and SHALL fail
naming each hook and input the hook refuses. It SHALL also fail when
`readonly:` is set and no hook it finds runs the write guard on both
`Bash` and `Edit`. `docs/agents/conventions.md` SHALL state the
workarounds for a third-party hook the check names.

#### Scenario: the plugin's own hooks pass the corpus {#verification/FR-1052/S1}
- **GIVEN** a fixture project whose only hooks are the plugin's, a `readonly:` glob `openspec/specs/**`, and its list exported (`verification/FR-1231`)
- **WHEN** `mix gatehouse.hooks.check` runs
- **THEN** it passes and names the corpus inputs it ran, among them `grep -rn '> x' openspec/specs`

#### Scenario: a hook that reads command text {#verification/FR-1052/S2}
- **GIVEN** the fixture of S1 plus a project hook that refuses any command containing `openspec/specs`
- **WHEN** the check runs
- **THEN** it fails naming that hook and the input `cat openspec/specs/verification/spec.md`

#### Scenario: no write guard {#verification/FR-1052/S3}
- **GIVEN** the fixture of S1 with the plugin disabled and no other hook
- **WHEN** the check runs
- **THEN** it fails naming the missing write guard and `readonly:`

## REMOVED Requirements

### Requirement: `verification/FR-1209` - the protected-path guard parses commands without failing

**Reason**: The write guard reads a shell command's writes
(`verification/FR-1227`) and is the plugin's one path hook
(`verification/FR-1311`). The Mix-per-call guard this requirement
describes (`protected-paths.sh` calling `mix gatehouse.openspec.protected_paths`)
starts a BEAM on every `Bash` call and lets every command through on any
problem of its own, so it is deleted with its modules.

**Migration**: Its four scenarios become cases of the write guard's
shell table (task 5.4): the bracket in a pattern and the variable target
outside pass, the read-only target is refused, and an unbalanced quote
naming a protected path is refused while one naming none passes.
