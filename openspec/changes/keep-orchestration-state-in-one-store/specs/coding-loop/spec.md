## ADDED Requirements

### Requirement: `coding-loop/FR-228` - orchestration state is classified by lifetime and reader, and each class has one home and one schema

`priv/state_classes.tsv` in the loop package SHALL list every kind of
orchestration state with its class, lifetime, reader, home and schema.
The classes SHALL be four: `truth` (specs, changes, tasks, decisions of
record and lessons; lives as long as the project; read by every agent and
person; home git), `run` (the orchestrator ledger entries of
`coding-loop/FR-196`, handoff records of `coding-loop/FR-222` and run
events; lives until archived; read by the loop and the orchestrators; home
the loop store), `preference` (a person's way of working that is not a
project fact; read by that person's sessions; home Claude memory) and
`view` (a file rendered from `run` state; read by a person or a tool; home
a path named by the view, never edited). `mix lagrange.loop state
classes` SHALL print the table, and `mix lagrange.loop state check` SHALL
exit non-zero, naming the writer, when a writer the loop or the
orchestrator skill names has no row, when a `run` kind has a home other
than the loop store, or when a `view` is written by anything but its
renderer.

#### Scenario: the table is printed {#coding-loop/FR-228/S1}
- **GIVEN** the shipped `state_classes.tsv`
- **WHEN** `state classes` runs
- **THEN** it prints four classes, and each row has a lifetime, a reader, a home and a schema name

#### Scenario: a writer with no class is named {#coding-loop/FR-228/S2}
- **GIVEN** the orchestrator skill naming a writer, `queue-note`, that has no row
- **WHEN** `state check` runs
- **THEN** it exits non-zero naming `queue-note`, and with a row added it exits 0

#### Scenario: run state outside the store is refused {#coding-loop/FR-228/S3}
- **GIVEN** a row that gives the kind `decision` the class `run` and the home `~/.claude/orchestrator`
- **WHEN** `state check` runs
- **THEN** it exits non-zero naming the kind and the home

### Requirement: `coding-loop/FR-229` - a decision carries what, why, evidence and undo, and a reversal names what it reverses

A `decision` entry (`coding-loop/FR-196`) SHALL hold in its `data` map:
`what` (at most 140 characters), `why` (at most 140 characters),
`evidence` (a list of at most 5 references, each a sha, a ledger key, an
event id or a repository path with an optional line), `undo` (a command
the orchestrator can run, or the word `none`) and, for a reversal,
`reverses` (the key of an earlier decision). `ledger put` SHALL refuse a
decision that lacks `what`, `why`, `evidence` or `undo`, naming the
field, and SHALL refuse an `evidence` entry that is not a reference of
those four forms. A decision SHALL stay immutable
(`coding-loop/FR-196`): a reversal SHALL be a new decision, and `brief
--orchestrator` and `view decisions` SHALL mark the reversed decision
with the key that reversed it. A decision with `undo: none` SHALL be
listed as such in the brief.

#### Scenario: a complete decision is stored {#coding-loop/FR-229/S1}
- **GIVEN** a decision with what, why, two evidence references (a sha and a path with a line), and `undo: mix lagrange.loop hold release x`
- **WHEN** `ledger put` runs
- **THEN** the entry is stored and `ledger list` shows all five fields

#### Scenario: a missing field is named {#coding-loop/FR-229/S2}
- **WHEN** `ledger put` is given a decision with no `undo`, then one whose evidence entry is `see chat`
- **THEN** the first is refused naming `undo`, the second naming the evidence entry and the four forms

#### Scenario: a reversal marks the earlier decision {#coding-loop/FR-229/S3}
- **GIVEN** decision `d1` and a later decision `d2` with `reverses: d1`
- **WHEN** `brief --orchestrator` and `view decisions` run
- **THEN** both show `d1` as reversed by `d2`, `d1` is unchanged in the store, and an edit of `d1` is still refused

### Requirement: `coding-loop/FR-230` - the decision log and the merge queue files are views rendered from the store, and a hand edit is detected and never read back

`mix lagrange.loop view decisions|queue [--out PATH]` SHALL render the
ledger's `decision` entries as a tab-separated file with the columns
date, person, what, why, evidence, undo and reversed-by, and its `merge`
entries as a Markdown list with each entry's state, to PATH (default
`~/.claude/orchestrator/decisions.tsv` and `merge-queue.md`), as a pure
function of the ledger: two renders with no write between SHALL be
byte-equal. A view SHALL begin with one header line that says it is
rendered from the loop store, names the command and holds the hash of the
body. `view --check` SHALL compare each view file with a fresh render and
print `drifted` with the first differing line for a file whose body hash
is not its header's, and SHALL change nothing. Nothing in the loop or the
skill SHALL read a view file as input.

#### Scenario: a render is stable {#coding-loop/FR-230/S1}
- **GIVEN** a ledger with three decisions and two merge entries
- **WHEN** `view decisions` and `view queue` run twice
- **THEN** each file's two renders are byte-equal, each starts with the header line naming the command and the hash, and the decisions file has seven columns

#### Scenario: a hand edit is detected, not absorbed {#coding-loop/FR-230/S2}
- **GIVEN** the files of S1 and a hand edit of one decision row
- **WHEN** `view --check` runs, then `view decisions` runs
- **THEN** the check prints `drifted` with the first differing line and changes nothing, the render restores the original row, and the ledger is unchanged throughout

#### Scenario: no reader takes a view as input {#coding-loop/FR-230/S3}
- **GIVEN** the loop package's sources and the orchestrator skill
- **WHEN** a source test searches for reads of the default view paths
- **THEN** it finds none

### Requirement: `coding-loop/FR-231` - memory keeps a person's preferences, and the project facts in it are listed with the home each belongs in

`mix lagrange.loop state memory --dir PATH` SHALL read the file names and
the declared `type` of the memory files under PATH, and for each file whose
type is `project` or whose name matches a change, lane or branch in the
repository SHALL print its name and the home it belongs in (`ledger
decision`, `ledger plan`, `spec`, `lesson`), with the command that
moves it. It SHALL read no file's body beyond its front matter, SHALL copy
no text, and SHALL move or delete nothing; a move SHALL be made only by
the person's command. Files typed `user` or `feedback` SHALL be listed
as staying. The orchestrator skill SHALL say that a project fact is
written to the ledger or git and not to memory.

#### Scenario: project facts are listed with a home {#coding-loop/FR-231/S1}
- **GIVEN** a memory directory with a `feedback` file, a `user` file and two `project` files, one naming an open lane
- **WHEN** `state memory --dir` runs
- **THEN** it lists the two project files each with a home and a command, lists the other two as staying, and no file changed

#### Scenario: nothing but the front matter is read {#coding-loop/FR-231/S2}
- **GIVEN** memory files whose bodies hold a distinctive marker string
- **WHEN** the command runs
- **THEN** its output holds no marker string

### Requirement: `coding-loop/FR-232` - the existing decision rows are imported once

`mix lagrange.loop import decisions PATH` SHALL read a tab-separated file
with the columns date, session, repo, what, why, evidence, undo and
append one `decision` entry per row that is not already in the ledger,
keyed by the hash of the row, with the row's date as the entry's time.
A field longer than its limit in `coding-loop/FR-229` SHALL be cut to the
limit and counted; an `evidence` field SHALL be split on whitespace and
commas and kept as references where they match the four forms and
otherwise dropped and counted; an empty `undo` SHALL become `none`. The
command SHALL print the rows imported, skipped as already present, cut and
dropped, SHALL leave the source file unchanged, and SHALL add nothing when
run again on the same file.

#### Scenario: rows become decisions {#coding-loop/FR-232/S1}
- **GIVEN** a file of three rows, one with a 300-character why and one with an empty undo
- **WHEN** the import runs
- **THEN** three decisions exist, the long field is cut and counted, the empty undo is `none`, and the source file is byte-equal to before

#### Scenario: a second import adds nothing {#coding-loop/FR-232/S2}
- **GIVEN** the result of S1 and one new row appended to the file
- **WHEN** the import runs twice more
- **THEN** exactly one decision has been added

#### Scenario: evidence that is not a reference is dropped and counted {#coding-loop/FR-232/S3}
- **GIVEN** a row whose evidence is `abc1234 see-chat lib/a.ex:3`
- **WHEN** the import runs
- **THEN** the decision holds the sha and the path with its line, and the output counts one dropped

### Requirement: `coding-loop/FR-546` - a standing permission is a declared rule with an owner and an expiry

`loop: [standing:]` SHALL hold entries each with `id`, `grants` (a list
of action names), `owner`, `expires` (a date) and `reason`, and config
validation SHALL refuse an entry that lacks one of them or repeats an
id. Each entry SHALL be contributed to the rules registry as the rule
`standing/<id>` with actor `orchestrator`, its owner and its expiry, so
the registry's listing for that actor shows it. A `decision` ledger
entry whose evidence cites `standing:<id>` SHALL be refused when no
entry has that id or the entry expired before the decision's date. The
watch SHALL open one inbox item per entry on the day it expires, naming
the entry and its owner.

#### Scenario: an entry without an owner is refused {#coding-loop/FR-546/S1}
- **GIVEN** `loop: [standing: [%{id: "small-docs", grants: ["approve"], expires: ~D[2026-12-01], reason: "docs only"}]]`
- **WHEN** the config is validated
- **THEN** it fails naming `small-docs` and the missing `owner`

#### Scenario: the registry lists the entry {#coding-loop/FR-546/S2}
- **GIVEN** a valid entry `small-docs` owned by `owner` expiring 2026-12-01
- **WHEN** the rules registry is listed for actor `orchestrator`
- **THEN** it holds `standing/small-docs` with owner `owner` and end 2026-12-01

#### Scenario: a decision citing an expired entry is refused {#coding-loop/FR-546/S3}
- **GIVEN** the entry `small-docs` expired on 2026-12-01
- **WHEN** a `decision` dated 2026-12-02 with evidence `standing:small-docs` is put, and another citing `standing:nothing`
- **THEN** both are refused, each naming the cited id and why

#### Scenario: the expiry is raised once {#coding-loop/FR-546/S4}
- **GIVEN** the entry `small-docs` expiring today
- **WHEN** the watch ticks three times that day
- **THEN** exactly one inbox item names `small-docs` and its owner

### Requirement: `coding-loop/FR-547` - orchestrator holds and claims live in the loop store with a tested lift

`mix lagrange.loop pause --change NAME --lifts COND` SHALL place a
`Lagrange.Loop.Store.Hold` on `change:NAME` with the lift COND, and SHALL
refuse a COND that is not `landed:<change>`, `handed_back:<change>`,
`at:<ISO 8601 time>` or `person:<text>`. Each watch tick SHALL lift, with
`lifted_by: watch`, an active hold whose `landed:` change is archived on
the base, whose `handed_back:` change has a ledger `lane` entry in state
`handed_back`, or whose `at:` time has passed. `status` SHALL list each
active hold with its target, reason, lift condition, who placed it and
its age. An orchestrator's claim on a change SHALL be the claim of
`coding-loop/FR-241`, and the shipped orchestrator skill SHALL name these
commands and no holds file outside the repository.

#### Scenario: a hold needs a lift the loop understands {#coding-loop/FR-547/S1}
- **GIVEN** no hold on `change:alpha`
- **WHEN** `pause --change alpha --lifts "when it looks fine"` runs, then `pause --change alpha --lifts handed_back:alpha`
- **THEN** the first is refused naming the four lift forms and the second places one hold with lift `handed_back:alpha`

#### Scenario: the watch lifts a met condition {#coding-loop/FR-547/S2}
- **GIVEN** holds with lifts `handed_back:alpha`, `at:` an hour ago and `person:operator sends files`, and alpha's ledger `lane` entry in state `handed_back`
- **WHEN** the watch ticks
- **THEN** the first two are lifted with `lifted_by: watch` and the `person:` hold stays active

#### Scenario: status shows each hold {#coding-loop/FR-547/S3}
- **GIVEN** the `person:` hold of S2, placed by `orchestrator` two days ago
- **WHEN** `status` runs
- **THEN** its line names `change:alpha`, the reason, `person:operator sends files`, `orchestrator` and `2d`

#### Scenario: the skill keeps no holds file {#coding-loop/FR-547/S4}
- **GIVEN** the shipped `lagrange-orchestrator` skill and its references
- **WHEN** they are searched
- **THEN** they name `pause --change` with `--lifts` and `claim`, and no text tells the reader to keep holds outside the repository

### Requirement: `coding-loop/FR-705` - one register lists every store an agent or a tool writes, in every package

`Gatehouse.Store` SHALL hold a register of stores to which each package
adds its rows through a module listed under `extensions:`, and a product
through `stores:` of `.gatehouse.exs`. A row SHALL name an id, the path
glob or table, the class, the schema, the writer module or command, the
readers, the retention and the merge mode (`union`, `rewrite`,
`database` or `none`). The classes SHALL be the four of
`coding-loop/FR-228` and two more: `telemetry` (a per-checkout event
file with no free text; home `<git-common-dir>/<package>/`) and `local`
(state of one person on one machine, never tracked). `mix
gatehouse.stores` SHALL print the rows, and `mix gatehouse.stores
--check` SHALL exit non-zero, naming the writer, when a module of a
package writes a path or table no row matches, when two rows claim one
path, or when a `local` or `telemetry` path is tracked by git. `mix
lagrange.loop state classes|check` SHALL read the same register, the
loop package's `priv/state_classes.tsv` being its contribution.
`Gatehouse.Store` SHALL refuse a store id contributed twice, naming both
contributors, and once the rule registry of
`declare-every-rule-in-one-registry` is on the tree it SHALL list each
store as a rule of that registry.

#### Scenario: a package's store is listed with its class {#coding-loop/FR-705/S1}
- **GIVEN** the shipped packages
- **WHEN** `mix gatehouse.stores` runs
- **THEN** it lists `events.jsonl` as `telemetry`, the ledger as `run`, `openspec/lessons.tsv` as `truth` and the hosts file as `local`, each with a writer, readers, retention and merge mode

#### Scenario: an unregistered writer is named {#coding-loop/FR-705/S2}
- **GIVEN** a fixture package module that appends to `_build/x/notes.tsv` and no row for it
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it exits non-zero naming the module and the path, and with a row added it exits 0

#### Scenario: a local path that git tracks is refused {#coding-loop/FR-705/S3}
- **GIVEN** a row of class `local` whose path a scratch repository tracks
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it exits non-zero naming the row and the tracked file

### Requirement: `coding-loop/FR-706` - every record carries one identity keyed by OpenSpec ids

Each row written to a store of class `run`, `telemetry`, or `truth` with
merge mode `union` SHALL carry the fields `at` (UTC), `repo`, `change`
(an OpenSpec change id), `task` (a task id of that change),
`requirement` (a requirement id), `actor`, `session`, `kind` and
`source`, each null when unknown and never omitted. `actor` SHALL be one
of `person`, `orchestrator`, `steward`, `loop`, `runner`, `subagent` and
`unknown`. A register row's schema SHALL name the identity fields it
maps and the column or key each is written to, and `mix gatehouse.stores
--check` SHALL fail a schema that maps fewer than the nine. A `change`,
`task` or `requirement` value that names no id in the tree SHALL be
written as given and reported by `--check` as dangling, never refused at
write time.

#### Scenario: the same act joins across stores {#coding-loop/FR-706/S1}
- **GIVEN** a fixture run of task `1.1` of change `x` that writes a ledger `lane` entry, a gate event and a lesson row
- **WHEN** the three rows are read
- **THEN** each holds `change: x`, `task: 1.1` and the same `session`, and a join on those fields returns the three

#### Scenario: a schema that drops an identity field fails {#coding-loop/FR-706/S2}
- **GIVEN** a register row whose schema maps eight of the nine identity fields
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it exits non-zero naming the row and the missing field

### Requirement: `coding-loop/FR-707` - a decision has one home, the ledger, whoever makes it

A decision by an orchestrator of any kind, by the steward or by a person
relayed through a client SHALL be a ledger `decision` entry
(`coding-loop/FR-196`, `coding-loop/FR-229`) with its `actor` and
`repo`. `Lagrange.Loop.Steward.Audit` SHALL write each action's start and
result as ledger entries with `actor: steward`, and the file at its
default path SHALL become a view of `coding-loop/FR-230` rendered by
`view decisions --actor steward`. `view decisions` SHALL take `--repo`
and `--actor` and print a `repo` and an `actor` column. No writer SHALL
append to a `decisions.tsv`, and the register SHALL list every
`decisions.tsv` as a `view`.

#### Scenario: the steward's actions are ledger decisions {#coding-loop/FR-707/S1}
- **GIVEN** a steward pass over a fixture policy that reruns one red step
- **WHEN** the pass ends
- **THEN** the ledger holds the start and result as `decision` entries with `actor: steward`, and no file was appended

#### Scenario: one view per repo and actor {#coding-loop/FR-707/S2}
- **GIVEN** a ledger with decisions of a platform orchestrator, a product orchestrator and the steward
- **WHEN** `view decisions --repo lagrange` runs
- **THEN** it holds only that repo's rows, with the `repo` and `actor` columns, and its header names the command and the body hash

### Requirement: `coding-loop/FR-708` - a change folder holds only the entries its schema declares

The `lagrange` schema SHALL list the entries a change folder may hold:
its artifacts (`.openspec.yaml`, `proposal.md`, `contract.yaml`,
`design.md`, `tasks.md`, `specs/`), `rehearsal.txt`, and the folders
`scr/` (change requests), `person/` (person runbooks), `proposed/`
(proposed text for a protected file) and `evidence/` (measurements,
patches, probes, spikes, inventories and any other supporting file).
`mix openspec.check` SHALL refuse any other entry in a change created
after this change's archive day, naming it and saying to move it under
`evidence/`, and SHALL list without failing the entries of older open
changes. Archived changes SHALL NOT be checked or moved.

#### Scenario: a new change with a loose file is refused {#coding-loop/FR-708/S1}
- **GIVEN** a change created after the archive day holding `residue/notes.md`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming `residue/notes.md` and `evidence/`

#### Scenario: an older change is listed, not failed {#coding-loop/FR-708/S2}
- **GIVEN** an open change created before the archive day holding `sort.tsv`
- **WHEN** `mix openspec.check` runs
- **THEN** it passes and lists `sort.tsv` for that change

### Requirement: `coding-loop/FR-709` - a tracked journal declares its columns and is written only by its command

Each tracked store whose merge mode is `union` SHALL begin with one
header line `# schema: <id> v<N>: <column>...` that matches its register
row, SHALL be declared under `append_only:` (`verification/FR-1292`), and
SHALL name in its row the one command that appends to it. `mix
openspec.check` SHALL fail a tracked journal whose header is missing or
differs from its row, and a row whose path is not declared
`append_only:`. A journal of the old header form SHALL keep its rows; the
new header SHALL be written once by its command.

#### Scenario: a journal without its header fails {#coding-loop/FR-709/S1}
- **GIVEN** a scratch repository whose `openspec/lessons.tsv` has rows and no `# schema:` line
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the file and `mix lagrange.lessons`, and after one run of that command it passes with every earlier row kept

### Requirement: `coding-loop/FR-710` - a store that repeats another is marked and its readers listed

A register row SHALL name `duplicate_of: <store id>` when its facts are
also written to another store, and `mix gatehouse.stores --check` SHALL
print each duplicate with its readers as a warning, never a failure. The
rows of `ledger.tsv`, `friction.tsv`, `review.tsv` and `seat-history.tsv`
SHALL name the events store of `verification/FR-1127` for the kinds it
holds. A store whose `duplicate_of:` names an unknown id SHALL fail the
check.

#### Scenario: duplicates are listed with their readers {#coding-loop/FR-710/S1}
- **GIVEN** the shipped register
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it exits 0 and prints `friction.tsv` as a duplicate of the events store with `Gatehouse.Friction` among its readers

### Requirement: `coding-loop/FR-711` - local state has one root per package

A store of class `local` SHALL live under
`$XDG_STATE_HOME/<package>/<repo-key>/` (with `~/.local/state` when the
variable is unset), where `<repo-key>` is the key of
`coding-loop/FR-404/S2`, and a checkout's derived file under
`_build/<package>/`. `mix gatehouse.stores --check` SHALL fail a new row
whose `local` path or checkout file lies outside these roots, and SHALL
list rows registered before this change's archive day with their path as
`legacy-path` without failing.

#### Scenario: a new local file outside the root fails {#coding-loop/FR-711/S1}
- **GIVEN** a new register row of class `local` at `~/.lagrange_hosts`
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it fails naming the row and the root it belongs under

#### Scenario: an existing stamp is listed, not failed {#coding-loop/FR-711/S2}
- **GIVEN** the shipped row for `_build/gatehouse_prepared`
- **WHEN** `mix gatehouse.stores --check` runs
- **THEN** it passes and lists the row as `legacy-path`

### Requirement: `coding-loop/FR-712` - agents write stores only through their commands

The path of every tracked journal and every view in the register SHALL
be a `readonly:` path for agent sessions (`verification/FR-1209`), the
generated `.gatehouse.exs` of `lagrange_gen` listing them, and an agent
SHALL append to a store only through the command its row names (`ledger
put`, `mix lagrange.lessons add`, the event writer). A person's session
SHALL be unaffected. The orchestrator, lane protocol and reviewer skills
SHALL name the command for each store they write, and the name check of
`coding-loop/FR-121` SHALL cover those commands.

#### Scenario: a direct append is refused, the command is not {#coding-loop/FR-712/S1}
- **GIVEN** an agent session in a scratch product generated by `lagrange_gen`
- **WHEN** it runs `echo row >> openspec/lessons.tsv`, then `mix lagrange.lessons add` with the same lesson
- **THEN** the first is refused naming the command, and the second appends a row with the identity fields of `coding-loop/FR-706`
