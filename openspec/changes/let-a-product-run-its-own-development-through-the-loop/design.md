## Context

Related changes, and what each leaves to this one:

- `run-a-change-through-a-coding-loop` and
  `review-and-land-a-finished-change` own the runner, the check
  (`coding-loop/FR-003`), the preflight (`coding-loop/FR-021`) and the
  landing (`coding-loop/FR-032`). This change adds settings that change
  what they call; it does not change their steps.
- `run-the-loop-the-same-on-every-host` (`coding-loop/FR-140`) closes the
  host profile's key list and says behaviour stays in `loop:`. Push is
  the one behaviour that differs by host, so D5 widens the list by two
  keys and keeps the rule's reason.
- `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-143` to
  `FR-147`) owns the thin role prompt and the skills. D7 adds one prompt
  field and one sentence to two skills.
- `land-every-lane-through-one-queue` (`coding-loop/FR-155` to `FR-157`)
  lands lane branches for an orchestrator. A branch a loop leaves under
  `landing: :branch` is what that queue takes; neither change needs the
  other.
- `read-a-products-openspec-dialect` reads a product's requirement
  headings, metadata and test tags. It does not touch the task picker, so
  `wait_on` (D6) is not covered there.

### Measurements

None. Nothing here changes a duration; the one cost the change adds is a
`sh -c` per preparation command, which replaces a direct process and is
not measured.

## Decisions

### D1. One place for product settings: the `loop:` section

Every new key goes into `Lagrange.Loop.Config`'s `@defaults` and
`validate/1`, the section `.gatehouse.exs` already carries under
`extensions: [Lagrange.Loop.Config]`. The loop reads it from the base, so
every host sees the same values (`coding-loop/FR-140`). Each default is
today's behaviour, except `wait_on` (D6): `gate_commands` is `%{}`, `mutation_command` is
`"mix gatehouse.mutate"`, `landing` is `:merge`, `remote` is `"origin"`,
`prepare` is the three commands of `Worktree.prepare/1`, `wait_on` is
`[markers: ["operator", "person"], prefixes: []]`, `text` is
`[language: nil, dashes: :any]`. The scenarios named in the proposal's
Consumers check them against the loop's existing tests, which stay
unedited.

Rejected: a second product file for the loop (a second reader, and
`.gatehouse.exs` already holds the section); keys on the host profile
(`coding-loop/FR-140` keeps behaviour off it, and they would then differ
by host).

Validation follows the file's style: `Keyword.validate!` for the shapes,
`ArgumentError` naming the key for a bad value, so a product learns at
load time and not in the middle of a run.

### D2. A gate command is an argv chosen by gate name

`Gate.check/4` already builds `[exe | head] ++ [gate, "--base", base,
"--json"]` from a `:command` option. A product's `mix precommit` is a
Mix alias that takes none of those arguments, so a head is not enough:
the gate name and flags must not be appended. The map `gate_commands`
therefore replaces the whole argv for the names it holds, and the base
reaches the command as `GATEHOUSE_BASE`, next to the `GATEHOUSE_ACTOR`
and `GATEHOUSE_LOOP` the check already sets. A pure function
`Gate.argv(commands, gate, base)` returns `{argv, args_appended?}` and
the existing test seam `:command` stays for the tests that use it.

`Runner.run/3` wraps its default `check` once with
`commands: config[:gate_commands]`, so the task check, the finish gate,
the preflight's base check and `PlanRun.check/4` all pass through the map
without each call site learning about it. `Staging`'s grading (`grade/4`, private), which names
`@gate "prepush"` itself, receives the map from its config the same way
(`coding-loop/FR-213/S8`).

The verdict is the exit status. `Gate.parse/2` already reads step lines
when the output has any and falls back to one finding naming the exit
status when it has none, so a product that prints nothing works and a
product that prints `readonly` or `test_integrity` step lines keeps the
gaming exit (16). No parser change.

Rejected: a single `gate_command:` head (RESHER's two gates differ, and
the appended arguments break an alias); a template with `{base}` and
`{gate}` placeholders (a second mini-language; the environment already
carries the base); running the command through `sh -c` (a list needs no
quoting and no shell).

### D3. Branch landing is the landing with its three moves left out

`Runner.land/3` calls `Land.land/5`, which rebases onto the base,
grades, merges and swaps the ref. Under `landing: :branch` the runner
skips that call. It grades the branch head once with the finish gate
through the same `grade` closure, and on a pass records
`branch_ready` with the branch, head, tree and the base's sha, then
returns `{st, :converged}` without adding the change to `st.landed`.
That one omission keeps `clean/1` (which removes only landed branches and
worktrees) from touching the branch.

What is not done is deliberate. No rebase, so the finish gate grades the
branch as the coder left it, not the merge result; the orchestrator's own
landing rebases and grades again, which is what a queue does anyway
(`coding-loop/FR-155`). No archive change: the archive commit is made
before landing today and stays, so the branch carries code and archive
together.

Three consequences are handled, not left to chance:

- **Watch does not restart the change.** `Watch.ran/1` collects every
  change that has a code loop in the repository, ended or not, and
  `decide/2` rejects those, so a change whose run is branch-ready is
  never started again. No change to `watch`.
- **GC would remove the branch.** `Gc.plan/2` treats a branch of an
  ended run as removable. A ready branch holds work the base lacks, so
  `Gc` keeps it until the base holds the recorded head
  (`coding-loop/FR-214/S5`). The check reads the `branch_ready` event
  and `git merge-base --is-ancestor`.
- **Several changes in one run.** Later changes of a line are cut from
  the previous change's merge; with no merge there is nothing to cut
  from. Rather than invent a rule, the preflight refuses a line of more
  than one change under `:branch`, naming the setting. The watch joins
  changes into a line only by its own rule (`Watch.decide/2`, `line_tasks`),
  and `:branch` leaves that rule alone: a product that wants one change
  per run sets `line_tasks: 0`, which makes every line a single change.

Rejected: a flag `merge: false` on `Land.land/5` (the runner would still
rebase and merge in the worktree); landing to a ref other than the base
(a second base to explain); making `:branch` apply to plan runs (a plan
that is not on the base leaves the next code run planless).

### D4. Push has a remote, and what is pushed follows the landing

`Runner.push/2` becomes `push(st, ref)`, where `ref` is the base branch
under `:merge` and the run's branch under `:branch`, and it uses the
effective remote. It still never forces, still returns a boolean, and
still does not change the outcome when it fails. The event gains
`remote`. The preflight gains one check: with `push` true and no remote
of that name (`git remote get-url`), one reason naming it. Refusing here
rather than tolerating the failure at the end is the user rule at work:
a failed push after hours of agent work is a cost the person finds out
about last, a refusal at the start costs nothing and names the one thing
to fix. The push itself still never fails the run.

Rejected: pushing the branch under `:merge` too (the base is what lands;
a backup of the lane is a separate wish); a `push_ref` key (the ref
follows from the landing mode).

### D5. The host profile takes `push` and `remote`

`HostProfile` gains the two keys in `@keys`, validates a boolean and a
non-empty string, and `on_host/2` puts the given values over the `loop:`
ones the way it does for `lanes` and `plan`. `block/2` and `lines/2` list
them beside the replaced value. `coding-loop/FR-140` says the profile
holds "only" eight keys; `coding-loop/FR-215` says it also accepts two.
The reason FR-140 gives, that behaviour must not differ by host, is kept:
whether a push happens and where is a fact about the host's network and
credentials, which the host alone knows, and no run's content depends on
it. Rejected: a `RESHER_LOOP_PUSH` style environment variable per
product (it is the workaround this change replaces, invisible to
`status`).

If `run-the-loop-the-same-on-every-host` is archived first, the archive
of this change MODIFIES `coding-loop/FR-140`'s key sentence; if this one
goes first, the text above stands as an addition. Task 9.2 checks the
order.

### D6. The picker's skip rule is data: marker keys and prefixes

`Tasks.runnable?/1` becomes `runnable?(task, wait_on)`. A marker key is
matched against `task.markers`; a prefix is matched against the task text
with `String.starts_with?/2`. Two lists, because the marker reader
(`Gatehouse.OpenSpec.Tasks`) accepts only `[a-z_]+` keys, so a
non-ASCII marker has to be a prefix. The parser is not touched: widening
its key class would change what every checker in `gatehouse_openspec`
reads. `task.text` is the text after the number, so "only at the start"
is the parser's own definition. The caller passes
`config[:wait_on]`; `Tasks.open/2` takes it as an argument with the
default list, so the existing calls compile and behave as before.

Decided by the owner on 2026-11-07: the default of `wait_on` is
`[markers: ["operator", "person"], prefixes: []]`. `{person: ...}` is
the marker `verification/FR-1118` introduced when it retired
`{operator:}`, but the picker skipped only `operator`, so a task waiting
on a person file was started by the loop. The default now skips both, so
Lagrange's own loop stops starting such tasks. This is the one default
that is not today's behaviour; a product that wants the old picker sets
`wait_on: [markers: ["operator"]]`. Task 7.1 carries the test and
`FR-217/S1` is written for the new default.

### D7. Text rules are a prompt field and a subject filter

`RolePrompt` already renders fixed fields in order. It gains `:text`
between the tools line and the protocol line, rendered only when
`language` is set, so the default bytes do not change
(`coding-loop/FR-218/S1`). The two shipped skills say that the language
is the `Text:` field's, English when absent; this keeps the rule they
state today for every loop that sets nothing, and removes the need for a
product to keep a forked copy of `lagrange-lane-protocol` in
`.claude/skills/` (`Skills.resolve/3` prefers a local copy, so that
fork is the only way today, and it drifts).

The dash rule has two halves. The prompt half is a sentence in the field.
The enforcement half is in the runner: `TaskCommit.commit/5` builds the
subject from the staged `tasks.md`, so `Gatehouse.OpenSpec.TaskCommit`
gains an optional `text:` function applied to the task text before the
72-character cut. `Worktree.commit_task/3` passes a function that
replaces each run of spaces and U+2013 or U+2014 with one spaced hyphen
when `dashes` is `:hyphen`. The other texts the runner writes
(`"CHANGE: plan"`, `"CHANGE: archive"`, `"CHANGE: repair KIND"`, the
merge subject) carry no dash today and need no filter; a test asserts it
(`coding-loop/FR-218/S3`). Files the coder writes are the coder's: the
loop does not rewrite them.

Rejected: rewriting the commit message after the commit (a second commit
or an amend: the hook already ran); refusing the task when its text holds
a dash (the user rule: accept it, repair it where the next stage sees
it); a general `commit_message:` template (a language of its own).

### D8. Preparation is a list of shell commands

`Worktree.prepare/1` becomes `prepare(path, commands)`; the default list
is the module attribute's three commands as strings. Each runs with
`sh -c` in the worktree under `MIX_ENV=test`, as `Finish.commands/3`
runs the finish commands, so a product may write `mix deps.get`,
`sh bin/setup` or `mise exec -- mix compile`. The error keeps its shape
with the command string in place of the argument list. `Runner` and
`Preflight.red_base/2` pass `config[:prepare]`; both used the fixed list.

The hooks clash needs no extra flag. `Gatehouse.Githooks.install/2`
already leaves a set, non-gatehouse `core.hooksPath` alone; what clashes
is the unset case, and leaving `mix gatehouse.githooks` out of the list
is exactly "do not touch hooks". A flag `hooks: :product` would say the
same thing a second way.

### D9. Adoption text is tested like code

The README section's skeleton is a literal `.gatehouse.exs` in a fenced
block; a test extracts it and loads it, so a renamed key breaks the
build rather than the reader. A second test lists
`Config.validate([])`'s keys and requires each to appear in the README or
usage-rules, which is the check that keeps G1 from reopening the next
time a key is added.

### D10. A branch-ready run opens no inbox item

Decided by the owner on 2026-11-07. The `branch_ready` event is the
record: it holds the branch, head, tree and base, and `status` shows it.
An inbox item (`Lagrange.Loop.Inbox`) would add a second place to read
the same fact, so none is opened. Nothing in the spec or the tasks
changes; scenario `coding-loop/FR-214/S1` already names the events a
branch-ready run holds.

## Reuse record

- `Lagrange.Loop.Config` and `Gatehouse.Config.Section` for every new
  key; no new reader.
- `Gate.parse/2` for the verdict of a product command; `Gate.check/4`'s
  existing `:command` seam, `GATEHOUSE_*` environment and
  `Worktree.snapshot_tree/1`.
- `Finish.commands/3` as the pattern for running a command string; its
  `sh -c` call.
- `Land.branch_of/2`, `Git.run/3` and `Git.runner_env/0` for the push;
  the finish-repair path (`Runner.fix/6`) for a red branch.
- `HostProfile.budgets/2`, `on_host/2`, `block/2` and `lines/2` for the
  two profile keys: the profile's existing replace-and-report mechanism.
- `Gatehouse.OpenSpec.TaskCommit`, the one task commit shape
  (`coding-loop/FR-145`), gaining one option rather than a second shape.
- `Gatehouse.OpenSpec.Tasks` (the marker reader) unchanged.
- Rejected: a product-side bridge module (the problem); `Gatehouse.Config`
  for a new file (the section exists); Hex or third-party libraries (none
  fits a keyword-list validation this small).

## Enforcement

- `coding-loop/FR-212`: `adoption_test.exs` loads the README skeleton and
  lists the keys; both run in `mix precommit` as part of the package's
  suite, and the docs link check of `.gatehouse.exs` (`docs: [links:]`)
  already covers `usage-rules.md`.
- `coding-loop/FR-213` to `FR-218`: tests in `lagrange_loop` over the
  `Lagrange.Loop.Case` fixtures (a repository, a scripted agent, shims on
  `PATH` that record their calls), the same style as `gate_check_test.exs`
  and `worktree_test.exs`. The default-unchanged scenarios (`FR-213/S2`,
  `FR-214/S3`, `FR-218/S1`) are the existing tests staying green plus one
  byte comparison.
- `coding-loop/FR-218/S5`: a text test over the shipped skills in
  `gatehouse_openspec`, beside `claude_plugin_test.exs`, which already
  reads them; the `prompt_names` step fails when a skill names a mix task
  that does not exist.
- The surface: `mix gatehouse.surface` checks the new public functions
  (`Gate.argv/3`, the profile accessors) against the
  package's `api.snapshot` and baselines; they are `@doc false` or
  `tier: :internal` unless a consumer outside the package uses them.

## Risks / Trade-offs

- [Seven settings are seven ways to misconfigure] Validation names the
  key at load, `status` prints the effective values, and the README
  skeleton is the one tested example a product starts from.
- [A product command that prints no steps hides gaming] The exit status
  still gates, but `readonly` and `test_integrity` never fire. The README
  says so in the gate section (`FR-212/S3`), and RESHER's own wrapper
  prints the two step lines as its draft plans.
- [`:branch` grades a head the base may have outrun] The orchestrator's
  landing grades the rebased head again. The record holds the base sha
  at grading, so a reader can see how far it moved.
- [`wait_on` prefix matches by accident] A prefix is literal, only at
  the start, case-sensitive, and a product picks it; a word that starts
  every task would skip them all, and the run then ends as a run with
  nothing to do ends, which `status` shows.
- [The `sh -c` preparation changes a failure message] The error names the
  command string instead of an argument list. No test or doc depends on
  the old text; task 6.1 greps for it.
- [Two specs say what the profile holds] D5.

## Migration Plan

Settings first (no behaviour reads them yet), then each key with its
code in the order of the tasks, gate commands before landing before push,
because the push reads the landing mode. The README last, so its
skeleton uses keys that exist. A product adopts by adding the keys it
needs to its `loop:`; a product that adds none sees no difference.

## Open Questions

None. Both questions raised by the first draft are decided in D6 and D10.

## Amendment 2026-11-18 (rules and gates review)

### Grounding

- RESHER's `mix.exs` defines `"openspec.check": ["cmd openspec validate --all --strict"]`
  (line 212), so a session in RESHER that runs the platform's
  `mix openspec.check` gets another program; its `precommit` (213) and
  `prepush` (234) are hand lists; `contract_test_paths` (41) switches on
  an environment variable.
- Its `tools/gates/` holds its own readonly, ceilings, approve,
  contract verify, ash_sync, dash and loop gate modules, each a copy of a
  platform check with product settings.
- `rebuild-the-gates-on-one-check-kernel` already owns packs
  (`verification/FR-1286`) and ledger declarations with derived kinds
  (`verification/FR-1320`); this amendment configures them.

### D11. `gate_commands` is a transitional route, removed by a last task

The existing tasks 2.1 and 2.2 build `gate_commands` and their lines
stay as written. Under the preset the key is refused by preflight
(`coding-loop/FR-548/S1`), so a product cannot run both; task 10.6
deletes the key, `mutation_command` and the argv route once a grep of
the known consumers finds no setting. Enforcement: the preflight
refusal, and task 10.6's grep in its verify line. Rejected: a MODIFIED
`coding-loop/FR-213` now, which would change approved task lines.

### D12. The preset's platform checks read product settings

The `:product` preset of `run-lagrange-on-the-framework-preset` lists
`readonly`, `ceilings`, `text`, `ash_sync`, `approve`, `contract_verify`
and `aliases`; each takes its options from its own config key, and a
product's checks enter through `gates: [packs:]`. A pack check whose id
equals a platform id fails registry build. Enforcement: the registry
build in `mix gatehouse.run` (`gates/FR-061/S2`) and the `--explain`
plan test (`S1`).

### D13. A ceiling is a ledger declaration

A product ceiling is the ledger of the check that measures it, declared
through `verification/FR-1320`, so its kind, owner, band and merge line
come from the kernel and no product module keeps a ceiling file of its
own. Enforcement: the kernel's derived-kinds listing and the generated
`.gitattributes` block (`gates/FR-061/S3`).

### D14. The aliases check reads `Mix.Project.config()[:aliases]`

It collects the task names of every loaded Lagrange package from
`Mix.Task.all_modules/0` filtered by application, plus each package's
declared alias names (`openspec.check`), and fails a product alias with
one of those names. Under the preset, `precommit` and `prepush` must be
exactly `["gatehouse.run <gate>"]`. Enforcement: the check runs in the
`:product` preset's precommit rung.

### D15. A per-file text ratchet uses the kernel ledger

`ratchet: true` on a forbid rule makes the text check count per file and
compare with its ledger; the kernel lowerer lowers a shrunk row and a
missing row is zero. Enforcement: the text check's verdict and the
kernel lowerer (`verification/FR-1335`). Rejected: a product module per
counted pattern (RESHER's cyrillic lint), the shape this removes.

### D16. Contract paths from `Gatehouse.OpenSpec.ContractPaths`

`tests/2` reads archived contracts and each change's `contract.yaml`
through the package's contract and `.openspec.yaml` readers, filters by
status and deduplicates; the mix task prints it. A product's `mix.exs`
calls the helper instead of an environment switch. Enforcement: the
helper's tests and the aliases check's neighbour, the contract verify
check, which uses the same helper.

### Reuse record (amendment)

- `verification/FR-1286` packs and `verification/FR-1320` ledgers, not a
  second mechanism.
- The `:product` preset of `run-lagrange-on-the-framework-preset`.
- The text check of `verification/FR-1223`, gaining one option.
- `Gatehouse.OpenSpec` contract and metadata readers for `ContractPaths`.
- `Lagrange.Loop.Preflight` for the `gate_commands` refusal.
- Rejected: keeping product copies of platform checks; a new env-driven
  contract path switch.

### Forward review

- When `rebuild-the-gates-on-one-check-kernel` changes the pack or
  ledger shape, `gates/FR-061` and `verification/FR-1335` follow it; they
  name its ids, not its fields.
- When the last product leaves `gate_commands`, task 10.6 runs; until
  then the preflight refusal keeps the two routes apart.
- If a third product needs a check the preset lacks, it ships as a pack
  first and moves into the preset only after two products use it.
