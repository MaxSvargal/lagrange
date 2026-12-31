# Changelog

## Unreleased

- `openspec: [task_families: [{NAME, PATTERN}]]` refuses a new open task that plans a module of a declared family by hand (`verification/FR-12283`); `{by hand: FAMILY, REASON}` is the way out, its word set by `task_family_exit:`. The check is new: a project with an `openspec/check.baseline` adds the row `Gatehouse.OpenSpec.TaskFamilies	0`.
- The region `mix gatehouse.openspec.ash_sync` renders opens with its checksum and holds each resource's facts and escape hatches as tables, embedded resources among them (`verification/FR-1222`); `Gatehouse.OpenSpec.AshSync.parse/1` reads the facts back, and `--check` names a region edited by hand apart from a stale one. Run the task once after taking the pin: a region with no checksum is stale.
- `openspec: [ash_verify: [coverage_registry: MODULE]]` names a module of the behaviour `Gatehouse.OpenSpec.AshVerify.CoverageRegistry`, against whose keys `mix gatehouse.openspec.ash_verify` grades a contract's `coverage_keys` (`verification/FR-1221`): a key it lacks is exit 3, an unavailable registry a note, and with none set the keys stay ungraded.
- `mix gatehouse.openspec.ash_verify` counts as scope creep a fact changed or removed since the baseline that the contract does not declare, a changed path under a `non_goals` `paths:` glob, and an escape hatch no `escape_hatches` entry names on a resource the change touches (`verification/FR-1220`); each item carries a `kind`, and an entry nothing grades is listed under `notes`.
- `openspec: [ash_verify: [implicit: MODULES]]` names modules of the behaviour `Gatehouse.OpenSpec.AshVerify.Implicit`, whose ids `mix gatehouse.openspec.ash_verify` leaves out of scope creep and lists under `implicit` (`verification/FR-1219`); `Gatehouse.OpenSpec.AshVerify.Implicit.Ash` answers what Ash adds. Empty by default.
- `openspec: [unrecorded_ceiling: FILE]` makes the `task_ledger` step count the ticked tasks with neither a `Fault-injection:` line nor a no-behavior marker, and fail above the number in the file; `openspec: [no_behavior: WORDS]` adds a product's words to that marker (`verification/FR-12284`).
- `mix gatehouse.openspec.status` ends with a fix line for every kind of finding (`verification/FR-12282`): `--list` ended with a `FunctionClauseError` while a finding in a change's metadata existed.
- The finding for a scenario with no test names the interpolated tag that begins as its id, with its file and line, and says to write the full id as a literal (`testing/FR-12288`).
- `mix gatehouse.openspec.ash_verify` reads relationships, state machines with their transitions, policies, embedded resources a type reaches, and more properties of attributes, arguments, identities and actions (`verification/FR-1218`).
- The escape hatches `mix gatehouse.openspec.ash_sync` notes on an action count inline preparations, resource-level steps and an inline `run` too (`verification/FR-1220`); an inline `run` rendered as a module.
- `mix gatehouse.openspec.ash_verify` grades relationships, state machines, `removed:`, `data_layer`, `non_goals`, `escape_hatches` and more keys of attributes, arguments, identities and actions, and takes `reason`, `why`, `what` and `note` as prose at every level (`verification/FR-1217`); each was an ungraded key and exit 3.
- `mix gatehouse.handback --quick --tests` reads the test files a lane's newly ticked tasks name after `Verify` (`gates/FR-2003`), and the lane protocol names the command as the lane's closing check.
- `hold_by: owner` in a change's `.openspec.yaml` reads as `person` (`verification/FR-1271`); each such hold was a finding and an inbox item.
- `mix gatehouse.openspec.approve CHANGE --commit --trailer "Co-Authored-By: NAME <EMAIL>"`, repeatable, adds that line to the approval commit (`verification/FR-12280`); any other key is refused before anything is written.
- An approval refuses a `proposed_contract_dir:` that is a file or holds no file, also for a change with no proposed contract (`verification/FR-12279`): an in-progress change read approved while nothing moved.
- An amendment of an approved contract is compared by every key of each approved scenario, `what:` too, not by `id`, `test` and `app` alone (`verification/FR-12278`): a changed or dropped key is the refusal `approve.narrows`, which names the scenario and the key.
- `openspec: [orchestrator_narrows: [except: NAMES]]` lets `mix gatehouse.openspec.approve CHANGE --narrow --by orchestrator` sign what an accepted SCR covers (`verification/FR-1213`); what the change, its contracts or its SCR mark as the person's stays refused with the reason. Absent by default: every narrowing is a person's.
- `mix gatehouse.openspec.approve CHANGE... --narrow` signs several narrowings in one commit, or none (`verification/FR-1213`), and the readonly step replays a narrowing, staged or committed, as its signer's (`verification/FR-9156`, `verification/FR-9170`): it named the contract of each as an edit.
- The rehearsal of an approval runs the clone's hooks with the dependencies of the tree (`verification/FR-9172`): they were refused as not locked.
- `mix gatehouse.lane.new` names the lane's own files as the sources of the modules it copies, and compiles again a module that embeds templates (`testing/FR-9176`): a lane's gate key read the source in the checkout the build came from.
- `mix gatehouse.openspec.approve` names every gap of a draft's metric, contract, proposed contract and forward review in one refusal (`verification/FR-12275`).
- The steps the session hook detaches wait for a seat by a bound of their own (`LAGRANGE_MIX_MAX_WAIT_S`, 7200): `mix gatehouse.lane.new` from an agent's shell on a busy host left the lane unprepared (`deployment/FR-12264`).
- `mix gatehouse.lane.new NAME --account ACCOUNT` copies the build and prepares the lane as the account that works in it (`testing/FR-12277`): no second copy to `_build/as-ACCOUNT`, no build root to set.
- The steps the session hook detaches wait for a seat by a bound of their own (`LAGRANGE_MIX_MAX_WAIT_S`, 7200): `mix gatehouse.lane.new` from an agent's shell on a busy host left the lane unprepared (`deployment/FR-12264`). Their `gatehouse.githooks` asks no seat where git can set the hooks path (`coding-loop/FR-2128`).
- `mix gatehouse.lane.new NAME --account ACCOUNT` copies the build and prepares the lane as the account that works in it (`testing/FR-12201`): no second copy to `_build/as-ACCOUNT`, no build root to set.
- The scan of the modules a tree defines is kept by file content for every checkout of the repository (`coding-loop/FR-12418`): a roadmap of a view or a lane scanned each source file again. `Gatehouse.OpenSpec.Tree.changes/2` reads the open changes alone and `Gatehouse.OpenSpec.Roadmap.awaiting/2` the planned drafts among them.
- **Breaking:** `Gatehouse.OpenSpec.ScenarioLinks.definitions/3` is `definitions/2`: the `cache?` argument is gone. Migration: drop it, and call `Gatehouse.SourceCache.save/0` after a scan of your own.
- `mix gatehouse.lane.new NAME` claims every change a section's `lane_changes/2` names for NAME with that of `--change` (`coding-loop/FR-403`); one refusal claims none and creates nothing.
- `mix gatehouse.openspec.approve` names every unanswered heading of the forward review in one refusal, not the first only (`verification/FR-1304`).
- The plugin holds each Bash command that begins with a word sequence of `openspec: [person_gated:]` until the person answers `Yes, run it` to a question that names it, once per answer, and records each run in `<git-common-dir>/gatehouse/command-runs.tsv` (`verification/FR-1139`). `standing_permissions:` entries cover a gated command with no question, only the main session uses either grant, and a gated `git commit` carries the matching `Approved-By:` trailer (`verification/FR-1140`). `mix gatehouse.openspec.gate_export`, run at session start and when `.gatehouse.exs` changed, hands both settings to the hook. `mix gatehouse.hooks.check` runs every Bash hook on read-only commands that quote the gated words (`verification/FR-1052`).
- `path-in-repo.sh LIST_FILE PATH` tells a guard whether a path lies in the repository of its path list; `contract-guard.sh` asks it, so it no longer refuses a write to another repository's `contract.yaml` (`verification/FR-1141`).
- The orchestrator skill runs a person-gated command itself, under a standing permission or after the person's answer (`references/person-gated.md`, `coding-loop/FR-195`).
- `mix gatehouse.lane.new` and the session hook wait for no seat on a host whose `mix` is `lagrange-mix` (`coding-loop/FR-2128`): the hook sets `core.hooksPath` with git, and a lane on its lock's cached dependencies runs no ready check. The copy lists the config files without reading every tracked file (`testing/FR-9176`).
- **Breaking:** `mix gatehouse.openspec.approve` and `Gatehouse.OpenSpec.Approve.approve/3` refuse a change that is already `approved` (`verification/FR-1116`); the task exited 0 before, and exits non-zero now after approving the rest. Migration: read the change's status first and leave out what is approved, or pass `--reapprove` when something waits in its proposed folder. An approval by a written rule (`by: {:rule, rule}`) is as before.
- `--reapprove` takes an `approved` change too, and moves a contract test written after approval from the proposed tests folder to `contract/` when the contract names it (`verification/FR-1117`); a test no contract names, or one over an approved file, is the refusal `approve.late_test`.
- A proposed contract that names a `contract/` test its proposed tests folder lacks, or whose folder is empty, is a finding and refuses its approval (`verification/FR-1114`). `--by orchestrator` leaves a change with `autonomy: human-authored` or `human` to the person (`verification/FR-1115`).
- `mix gatehouse.openspec.approve CHANGE... --commit` first commits the proposals HEAD lacks, without hooks, and then every approval in one commit with one gate run; a refused commit puts the files, the index and HEAD back and is the refusal `approve.commit_refused`. `--check` makes the same commit with its hooks on a throwaway clone and prints what the gate refuses (`verification/FR-9172`).
- The `readonly` step passes an approval that is staged and not committed, of one change or several, when the index is exactly what approving those changes makes of HEAD (`verification/FR-9170`). A product's own step asks `Gatehouse.OpenSpec.ApproveReplay.staged/2`, which gives an `agent` or a `runner` nothing. It compares a copy of the index: git kept the times of the compared tree in the real one and then missed a later edit of the same length.
- A proposed contract may repeat a row of the approved `contract.yaml`, also one whose test lies in `contract/`: the entry rules judge only the rows that differ from it (`verification/FR-9171`).
- The link check refuses a tag key given twice above one test, or twice at module or describe level (rule `doubled_tag`, `testing/FR-016`): ExUnit keeps only the last, so the first scenario lost its test. The finding gives the line and the list form, `@tag scenario: [a, b]`.
- `mix gatehouse.openspec.archive` writes the `promoted.tsv` row of each contract test and deletes the archived `contract/` (`testing/FR-080`); a contract test no live test grades refuses the archive before anything is written. `Gatehouse.OpenSpec.Archive.run/3` takes `promote: false` for a tree without the suite.
- An open task that by its own mark writes no behaviour (`{no-behavior: REASON}` in every spelling, `{person:}`, `{later:}`) holds no task of a dependent change, and a dependency with nothing else open is met before its archive (`verification/FR-9123`). A scope deferral signed with any `hold_by:` but `orchestrator` frees its dependents (`verification/FR-10634`). `mix gatehouse.openspec.roadmap --chains` prints the approved changes with a free task, `runnable` in `--json`.
- The shipped `lagrange-orchestrator` skill is at most 9,000 bytes: its first 5,000 characters hold the "Never" list and the person's decisions, and the full steps moved whole into its references. The compaction hook, the plugin agent and the loop's `resume:` line load it as `gatehouse-openspec:lagrange-orchestrator`.
- The hand-back listing remembers a branch that has not landed as well as one that has, so a quiet watch tick asks git nothing about a branch whose tip and `main` did not move. After `main` moves it asks again only about the branches whose paths, or whose change's `tasks.md`, the new commits touch.
- `Gatehouse.OpenSpec.Ready.tasks/4` takes `:settings`, so a caller that reads many changes evaluates `.gatehouse.exs` once.
- The plugin marks a session an orchestrator client on its own machine when it loads the `lagrange-orchestrator` skill or starts as the plugin's agent (`coding-loop/FR-10305`), and after each compaction of such a session adds the re-orientation as context: reload the skill, run `brief --orchestrator` through the host's MCP or ssh first, start the inbox wait and read the memory index's hard rules (`coding-loop/FR-10306`). `mix gatehouse.openspec.skills --role operator` enables the plugin at local scope for Claude Code and writes the `lagrange-loop` entry as an ssh command when the estate names a loop host; `Gatehouse.OpenSpec.SkillsInstall.loop_host/1` (`coding-loop/FR-10307`).
- `mix gatehouse.openspec.lane.new` and the plugin's `gate-worker.sh` and `session-start.sh` copy deps and `_build` with `-p`, keeping mtimes on every path, so a Linux lane does not recompile its dependencies (`coding-loop/FR-2026`).
- The `task_ledger` step declares `load: :steady` (`testing/FR-1378`): a red ledger fails at once instead of waiting for a seat under its load ceiling.
- The shipped `lagrange-orchestrator` skill runs `mix gatehouse.heavy room --running N` before each local spawn or local loop, spawns none while it exits 75, asks again when an agent hands back or after ten minutes, and never stops, pauses or renices a running agent for load (`coding-loop/FR-619`).
- `Gatehouse.OpenSpec.ContractComparator` judges an amended contract's
  top-level key and contract test file as `:additive` or `{:narrower, reason}`
  (`verification/FR-1212`); its default `Gatehouse.OpenSpec.ContractComparator.Lines`
  keeps list elements, mapping keys, a `version:` that does not shrink and a
  test file's approved lines in order.
- A queued entry that supersedes others carries their `approve` names after
  its own, less the changes `main` already carries as approved, and the
  supersede record names them as `carried`; `--no-carry` keeps only the
  entry's own names and records the rest as `dropped`
  (`coding-loop/FR-1573`).
- `mix gatehouse.land enqueue --from-handback PATH` queues a lane from its
  hand-back record's `landing` section: it refuses a failed status, naming
  its cause, and a tip the remote does not hold, naming both shas, and
  supersedes the entries the record names. `mix gatehouse.lane.push` records
  the tip (`coding-loop/FR-955`).
- A promotion ledger row may name a scenario id in its live column
  (`testing/FR-943`). The archived-scenarios check passes an id row when a
  test here or under an `upstream:` root keys it by `subject:` or
  `scenario:`, and fails a path into an upstream whose test keys an id,
  naming the id.
  `mix gatehouse.openspec.promoted --rekey` rewrites such paths to the id
  (`PromotedPointers.rekey/3`); `stale/2` and `fix/2` skip id rows.
- `mix gatehouse.metrics` lists the ten test files with the largest run time
  in the reported week, each with its median, budget, runs and share of the
  week, from the durations store or `--store PATH`, and under each
  repository's `slow` in `--json` (`verification/FR-1150`).
  A file over its budget in every run of a week with at least five runs, or
  in the week before and this one, gets one `slow:<path>` row in the lesson
  journal a week, its cost the median's excess times the runs in minutes.
- Depends on `lagrange_boundary` at compile time: the package boundary is `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and exports the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

- `mix gatehouse.openspec.records` reads every `tasks.md` under `changes/`,
  archive included, and prints each ticked task's `tick_requires:` note
  whose path no longer exists, looking a change's path up under its
  archived folder and accepting the paths the `openspec: [removed_files:]`
  file lists; any dead record exits 1 (`verification/FR-1398`).
- `mix gatehouse.openspec.citations --remap [--write]` maps each line
  citation of an open change's `proposal.md` and `design.md` through
  `git diff -U0` from the document's last commit to the working tree, and
  prints a citation inside a changed hunk as needing a reader.
- The plugin's `SessionStart` hook seeds a linked worktree that lacks `deps/`,
  `_build/` or the `node_modules/` beside a tracked `package.json` with a clone
  of the main checkout's, copy-on-write on macOS (`cp -c`) and on Linux
  (`cp --reflink=auto`), a cloned `_build` dropping the prepare stamp and the
  `compile.erlang` manifests (`testing/FR-1507`).
- `Gatehouse.OpenSpec.Land.Train` forms a repository's next train
  (`coding-loop/FR-849`): `due?/3` once the newest entry settled
  `land: [settle_s:]` (300) or the oldest waited `max_wait_s:` (1200),
  `pick/2` at most `max_lanes:` (3) entries, approvals first, and `form/3`
  merges them in queue order in a throwaway worktree, holding a conflicting
  entry with its paths. `drain/3` proves a queue train by train; a red
  train follows `Gatehouse.OpenSpec.Land.Split`: a tree red splits in
  halves, smallest first, before any queued entry, a culprit red alone is
  held, a head red alone twice joins no train, and a host or base red
  reruns once (SCR-001 and SCR-002 of `keep-one-train-in-flight`, proposed).
- An approval's `Person:` trailer comes from `Gatehouse.Person.git/1`, the
  same name a ceiling raise records (`verification/FR-1277`).
- `mix gatehouse.openspec.skills` installs only the skills a product
  declares under `skills: [only: [...]]` of `.gatehouse.exs` (all when it
  declares none) and removes a recorded skill no longer declared; `--check`
  names such rows `stale` (`coding-loop/FR-380`). `--role operator`
  installs the other shipped skills and the `lagrange-loop` MCP entry as
  local-only files, recorded in `.gatehouse/skills.local.json` and listed
  in `.git/info/exclude` (`coding-loop/FR-383`). The loop role no longer
  writes the MCP entry and removes the one it recorded. Agents `codex`
  (`.agents/skills/`, `.codex/config.toml`) and `agents` (`.agents/skills/`)
  join `claude` and `cursor` (`let-a-product-pick-the-shipped-skills`).

- `Gatehouse.OpenSpec.ReviewScope` is the scope source of `mix
  gatehouse.review` (`verification/FR-906`): it names each Ash resource the
  diff alters that the `contract.yaml` of its change (`--change`, else the
  commits' one `Change:` trailer) does not declare. List it under `review:
  [sources:]` of `.gatehouse.exs`.

- `Gatehouse.OpenSpec.Lessons` checks a change's `lessons:` guards and the
  ledger's `guarded` rows (`verification/FR-1016`), and
  `Gatehouse.OpenSpec.Citations` resolves a new change's `path:line`
  citations (`verification/FR-1018`). `mix openspec.check` runs both.
- A task commit's subject is `CHANGE TASK: TEXT` with TEXT the task's first
  sentence cut at a word boundary to 50 characters, not its first line cut
  to 72 (`coding-loop/FR-237`).
- `openspec: [spec_cap: n]` replaces the per-spec `bytes:` rows: a spec
  over the cap is reported, and a row file still present is named as no
  longer read (`verification/FR-071`). Without a cap the rows are read
  as before.
- `mix openspec.check` requires a raised limit row's `# change: <id>` to
  name an open or archived change whose design names the row's file or
  key (`verification/FR-1093`).

### Breaking

- The plugin no longer ships the pawl adapter template
  (`priv/claude_plugin/pawl/conf.sh`), and its description and usage rules
  no longer mention it (`platform/FR-220`, change
  `retire-the-pawl-adapter-from-the-plugin`). Migration: delete
  `.loop/conf.sh` if it came from the template, and run `mix lagrange.loop
  setup`.

- `gatehouse_openspec/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Gatehouse.OpenSpec.Status.status_of/1` is removed: a change's
  `.openspec.yaml` is read once by the tree with a YAML parser
  (`Gatehouse.OpenSpec.Metadata`), and each change carries its parsed keys
  as `metadata` (`verification/FR-1024`).
- `Status` fails a product whose change names a dangling `depends_on`, a
  cycle, or a `stream:` that `openspec: [streams:]` does not list: a
  dependency that names no open or archived change is now a finding
  (`verification/FR-1012`).

### Changes

- `Gatehouse.OpenSpec.Approve.approve/3` is documented and public: the
  coding loop's plan approval calls it with `by: {:rule, rule}`,
  `person:` and `trailers:` (`coding-loop/FR-027`, change
  `start-a-loop-when-a-change-is-approved`).
- `mix gatehouse.openspec.approve CHANGE --reapprove` approves an
  `in-progress` change on the same conditions as a draft (strict
  validation, the status check, the proposed contract, escalation and
  the actor rules) and keeps it `in-progress`, so an amended proposed
  contract becomes its `contract.yaml` (`verification/FR-1103`).
  `Gatehouse.OpenSpec.Approve.approve/3` takes `reapprove:`. Without the
  flag the in-progress refusal stays, its `fix:` line naming the flag.
- Each refusal of `mix gatehouse.openspec.approve`, `status` and `ids`
  ends with the `fix:` line of each of its keys, from gatehouse's
  `priv/refusal_fixes.tsv` (`verification/FR-1102`): the status refusal
  names `mix gatehouse.openspec.status --fix` where it repairs, the
  in-progress one `--reapprove`. `Gatehouse.OpenSpec.Approve.approve/3`
  returns `fixes:`, the key of each refused change in order, and refuses
  an in-progress change apart from a verified or archived one.
- `mix gatehouse.openspec.task_commit CHANGE TASK` commits what is staged
  as one task, with the message `Gatehouse.OpenSpec.TaskCommit.message/3`
  builds: the subject `CHANGE TASK: TEXT`, then `Change:`, `Task:` and
  any `--trailer` from `Test-Rewrite:` and
  `Co-Authored-By:` (`coding-loop/FR-145`). It reads the tick from the
  staged `tasks.md` and refuses, naming the cause, on nothing staged, an
  unknown or open task, or another trailer. The subject fails this
  repository's commit-msg hook; SCR-001 of
  `give-each-loop-role-a-versioned-skill` asks the owner for a subject
  that passes.
- `Gatehouse.OpenSpec.TaskCommit.commit/5` takes `env:`, the environment
  the commit runs under, so its hooks see the caller's actor; the loop's
  runner passes `GATEHOUSE_ACTOR=runner` (`coding-loop/FR-145`).
- The plugin registers a `SubagentStop` hook, `stop-on-running-job.sh`
  (`verification/FR-1104`): a subagent whose transcript shows a
  background shell with no completion or `TaskStop` after it is
  blocked once from ending its turn, with the job ids and how to wait
  for or stop them. With `stop_hook_active` set, or no readable
  transcript, the stop passes.
- `lagrange-lane-protocol` gains a "Harness" section: read before edit,
  no `sleep`, gates in the foreground with a 10-minute timeout, no turn
  ended on a running job, background jobs stopped before the hand-back.
  The plugin's version is 0.2.0.
- The commit hooks grade the checkout each `git ... commit` of a command
  commits in: its `-C` options applied in order, else the session's
  `cwd` (`verification/FR-1050`). A commit into an ungated directory
  passes; two commits grade both checkouts.
- `session-start.sh` records in the stamp, after the lock's hash and
  env, each of `MIX_DEPS_PATH` and `MIX_BUILD_PATH` it prepared with, as
  an absolute `NAME=path` line, and `scoped-tests.sh` runs an edited
  test with the paths its checkout's stamp records; a checkout with no
  stamp keeps the hook's environment (`verification/FR-1051`).
- `mix gatehouse.hooks.check` runs each `Bash` `PreToolUse` hook of the
  project's and the user's Claude settings and of the plugins they
  enable over read-only commands, 10 s each, and fails naming each hook
  and the command it refuses (`verification/FR-1052`).
- The plugin's commit gate runs beside the agent (`testing/FR-1033`):
  `precommit.sh` keeps the `readonly` and `test_integrity` guards in
  front and refuses a commit on top of a red verdict, and the new
  `PostToolUse` hook `background-gate.sh` runs the rest of
  `mix gatehouse.run precommit` after the commit in a shadow worktree,
  recording the verdict by tree hash. Nothing starts under
  `GATEHOUSE_LOOP`.
- `Gatehouse.OpenSpec.Renumber` renumbers a lane's draft ids the base has
  since taken during `mix gatehouse.handback`'s trial merge, in the
  change, the lane's tests and its contract draft, as one commit; an id
  of a change past `draft` fails the hand-back naming both claimants
  (`verification/FR-1031`).
- `mix gatehouse.openspec.id_next` reserves the ids it prints for the
  current branch in `<git-common-dir>/gatehouse/ids.tsv`, under a lock,
  so lanes in worktrees of one clone get distinct ids; a reservation ends
  when the base branch declares its id or its branch is deleted. Ids the
  base declares count as taken. `--peek` prints without reserving
  (`verification/FR-1105`, `Gatehouse.OpenSpec.IdReservations`,
  `Gatehouse.OpenSpec.IdNext.reserve/4`).
- `approve`, `status`, `ids` and the plugin's `precommit.sh` record each
  refusal in the friction ledger (`verification/FR-1106`).
  `lagrange-orchestrator` 0.1.1 runs `mix gatehouse.report --friction` at
  the start of a session and names the top five causes in its plan.
- New checks `Gatehouse.OpenSpec.ChangeFiles` (`verification/FR-1070`) and
  `Gatehouse.OpenSpec.Consumers` (`verification/FR-058`), and new tasks
  `gatehouse.openspec.ash_sync` (`verification/FR-074`, `FR-1069`),
  `.evidence` (`FR-1071`), `.hygiene` (`FR-1072`), `.archive_ready`
  (`FR-1073`) and `.scenario_skeleton` (`testing/FR-018`), with the
  settings `consumer_roots:`, `change_files:`, `ash_sync:` and
  `archive_ready:` (change
  `move-the-openspec-process-tasks-into-gatehouse-openspec`).
- `mix gatehouse.sessions ingest` records each agent's tokens, model,
  effort, tool uses, parent and list-price USD as an `agent_usage` event
  (`coding-loop/FR-168`, change `record-agent-work-in-one-event-shape`),
  counting usage once per message id and adding only new messages on a
  later run. No transcript text is kept.
- The same ingest records an `agent_reliability` event per agent (failed
  hand-back, resumes, nudges, questions, never-ask brief, stalls;
  `coding-loop/FR-170`) and a `wait` event `on: person` per answered
  question of a top-level session (`coding-loop/FR-169`).
  `Gatehouse.OpenSpec.Sessions.ingest/2` returns counts per kind.
- `mix gatehouse.openspec.person` on the default window appends a
  `person_item` event `opened` for each item not recorded open and
  `closed` for each recorded open item it no longer lists
  (`coding-loop/FR-169`), through `Gatehouse.OpenSpec.PersonQueue.record/3`.
- `Gatehouse.OpenSpec.Metrics.week/2` computes, over a window, each
  landed lane's and change's lead time, first-pass rate by attempt (raw
  and after flakes) and rework (`verification/FR-1130`, change
  `report-cost-speed-and-quality-each-week`), from the events and the
  first-parent history `Gatehouse.OpenSpec.Metrics.History.read/3` reads.
- The same report counts escaped defects (`verification/FR-1131`): a
  blocking step green on one base head and red on the next it ran on,
  less flakes, environment failures and quarantined tests, and reverts;
  each attributed to the one landing between, or listed as ambiguous.
- It prices the work (`verification/FR-1132`): tokens and list-price USD
  per landed task, change and class, orchestrator and unattributed spend
  as overhead, and the north-star USD per accepted landed task; a task
  is accepted when kept 14 days and, if critical, accepted by a person.
- It reports operations (`verification/FR-1133`): waits by what was
  waited on, open person items and the oldest one's age, agent
  reliability per lane and per actor, and review quality as the
  confirmed share of disposed findings and the misses.
- `mix gatehouse.metrics` prints the weekly report
  (`verification/FR-1134`): north-star and guardrails against the
  ratcheted targets in `ops/baselines/metrics.tsv`, four weeks of
  trends, the tables, and a data-quality line; it exits 0 on a missed
  target, reports several `--repo` checkouts with a total, and appends
  a `metrics_week` event to each. `--write` only tightens a target;
  `--raise` loosens one for a named change; `--json` prints the figures
  as one object for the nightly rung.

- `mix gatehouse.openspec.ash_verify` ships here (`verification/FR-1077` to
  `FR-1080`, change `move-the-ash-contract-verifier-into-the-framework`):
  it grades a change's `contract.yaml` against the product's Ash DSL and the
  scenario tests in the change, exiting 0 to 3. A product names its domains,
  default app, capability probes, solo task and parallelism under
  `openspec: [ash_verify: [...]]` (`Gatehouse.OpenSpec.AshVerify.settings/1`);
  with none set it reads the `ash_codegen:` projects' domains and runs in
  the root. A `requires:` name no probe answers for is exit 3, listed under
  `unknown_capabilities`. A product's solo task speaks
  `Gatehouse.OpenSpec.AshVerify.Solo`.
- `lagrange-orchestrator` runs lane mode only while no `lagrange-loop`
  server is connected and `Mix.Tasks.Lagrange.Loop` does not load;
  otherwise it runs `mix lagrange.loop` locally. Lanes get thin prompts
  that name `lagrange-lane-protocol`, branches `loop/CHANGE/lane-N`, and
  are reviewed and landed through `lagrange-reviewer` with the records
  the runner writes (`coding-loop/FR-127` as SCR-001 decided,
  `coding-loop/FR-145`). Each `lagrange-*` skill ships `evals/evals.json`
  with at least three graded prompts (`verification/FR-1061`).
- `mix gatehouse.openspec.skills --agents claude,cursor [--scope project|user]`
  installs the shipped skills into `.claude/skills/` or `.cursor/skills/`,
  records what it wrote in `.gatehouse/skills.json`, never overwrites a
  file it did not write or one edited since, and adds the `lagrange-loop`
  MCP entry once the loop loads; `--check` reports drift and `--uninstall`
  removes its own files (`coding-loop/FR-128` to `FR-131`, change
  `install-the-skills-into-claude-code-and-cursor`).
- The plugin ships the `lagrange-orchestrator` skill under
  `priv/claude_plugin/skills/`, and the manifest's `skills` entry lists
  that directory beside `usage-rules/skills/` (`coding-loop/FR-120`,
  change `ship-the-orchestrator-skill`). It turns a chat into the
  orchestrator of the Lagrange coding loop, or of parallel lanes when no
  loop server is connected.
- `mix gatehouse.openspec.bytes --write` lowers a spec's row to its size
  rounded up to the next 1000 bytes, as `--reset` writes it, so the
  headroom `--reset` gave survives (`verification/FR-071`).
- `Gatehouse.OpenSpec.CitedIds` counts no `fixture-*` id, and fails one
  cited outside a `test/` directory (`verification/FR-1030`). A `\n`, `\t`
  or `\r` escape before an id is no longer read as part of its namespace.

- A requirement id at the start of a heading's title reads with or without
  backticks (`verification/FR-999`).
- `tests: [key_tags:]` names the tags a test is keyed by; unset, `subject`
  then `scenario` (`verification/FR-999`).
- `.openspec.yaml` is read with a YAML parser, so a block list reads as a
  list; the status fix writes one key and leaves every other line as it
  was. `openspec: [proposed_contract:]` names where a draft keeps its
  contract (`verification/FR-1024`).
- `Ids`, `Status` and `ScenarioLinks` report `warned` with an advisory
  finding when they read no requirement, no change, no scenario or no
  keyed test (`verification/FR-1001`).
- `Gatehouse.OpenSpec.Roadmap.planned?/3` and `maintenance?/3` say whether
  a draft is planned and whether it is maintenance; `openspec:` gains
  `streams:` and `milestones:` (`verification/FR-1011`).
- `mix gatehouse.openspec.roadmap` prints each open change in its wave
  with its state, the archived changes and each milestone, as text,
  `--json` or `--markdown`, and writes no file (`verification/FR-1011`).
- `mix gatehouse.openspec.schemas` keeps a product's `openspec/schemas`
  directory: it links each shipped schema the directory lacks inside it
  and removes nothing (`verification/FR-1000`).

- `spec refs` resolves a loaded module only from a beam of the project, its apps or its dependencies. A beam an app the project no longer has left in `_build` no longer resolves a name, so a baseline row is not called resolved when no source defines it (`verification/FR-073`).
- The schemas are `lagrange` and `lagrange-minimal`; `axonn` and `axonn-minimal` resolve through symlinks (`deployment/FR-121`).
- The package is a Claude Code plugin (`.claude-plugin/plugin.json`): a
  PreToolUse hook runs `mix precommit` before a `git commit` in a project with
  `.gatehouse.exs`, a PostToolUse hook runs an edited test file, and the OpenSpec
  skills ship from `usage-rules/skills`, which now read their paths from
  `.gatehouse.exs`. `priv/claude_plugin/pawl/conf.sh` is a pawl adapter template.

- `mix igniter.install gatehouse_openspec` (`mix gatehouse_openspec.install`)
  composes `gatehouse.install` and adds the `openspec:` section, an `openspec`
  prepush step, the `openspec.check` alias and the schema link on `mix setup`.
  Without an `openspec/` tree it changes nothing. `Gatehouse.OpenSpec` is a
  `Gatehouse.Check`, so `{:openspec, Gatehouse.OpenSpec}` is a gate step.

- `Gatehouse.OpenSpec.CitedIds` counts, per namespace, the requirement ids
  source under `trees:` cites and no living spec, active change or upstream
  spec holds, and fails a namespace over its row in the `cited:` ceiling;
  `CitedIds.Lowered` reports one under its row. `mix gatehouse.openspec.cited
  --write` writes the rows. `mix gatehouse.openspec.id_next` skips every
  number the source cites. `ScenarioLinks.requirements/1` lists the held
  requirement ids.

- `mix gatehouse.openspec.schemas` links `openspec/schemas` to the shipped
  schemas of the `gatehouse_openspec` the project resolved, read at run
  time, and `mix gatehouse.openspec.check` repairs that link first. A file
  or directory already at that path is refused and named for what it is.

- Ships the process defaults under `priv/openspec/`: the `axonn` and
  `axonn-minimal` schemas, the `scr.md` and `question.md` templates and the
  process principles.
- Ships the `openspec-*` agent skills under `usage-rules/skills/`, for a
  project's `usage_rules` `package_skills`.

## 0.1.0

- First release: the OpenSpec process checks and the mutation recorder,
  extracted from the Axonn repository's `openspec.check` tasks.
