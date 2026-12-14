# Lagrange.Loop

Runs a product's OpenSpec change through a coding loop: a worktree and
branch per change, a run per open task, the agent CLI as coder and the
product's gate as grader. A passing task is committed by the loop; a
failing one gets repairs, a restart on the fallback model, then a park
with a question for a person.

    mix lagrange.loop setup
    mix lagrange.loop run CHANGE --dry-run
    mix lagrange.loop run CHANGE [CHANGE ...] [--base REF] [--from LOOP] [--model NAME]
    mix lagrange.loop status
    mix lagrange.loop log [LOOP | RUN]
    mix lagrange.loop answer RUN TEXT

The loop keeps its runs, task runs and events in its own Postgres
database, `LAGRANGE_LOOP_DATABASE_URL`, default
`ecto://localhost/lagrange_loop`.

## The shared store

That database is shared by every product loop on the host, and each
loop runs on its own Lagrange pin, so a migration one pin applies meets
writers of every older pin still running. A schema change is expand
first, contract later: a column an older pin does not write gets a
database default (or stays nullable), and a constraint that refuses an
older pin's rows comes only once every running pin carries the writer
(`coding-loop/FR-10462`). A migration under `priv/repo/migrations` that
adds or modifies a column to `null: false` without a `default:` is
refused by the store's test, unless the same or a later migration gives
the column a default, or the file carries `# every pin writes: REASON`
naming why every running pin already sets it.

## Answering a parked run

`mix lagrange.loop answer RUN TEXT` puts the run's kept diff back and
resumes its coder with TEXT; the check and the commit follow as for any
turn. Two asks take a special answer:

- An overflow takes `rewrite: REASON`: the task's stable parts are
  reverted and it starts again in a new session from its partial notes.
- A commit the repository's hook refused (a task, plan, repair,
  stable-part or revert commit) parks the run with the hook's first
  lines and the checked tree kept under the run's ref. `subject: TEXT`
  commits that tree with TEXT as its subject, with no turn and no check,
  when the answer brought no base commit in; any other answer, or a base
  that moved, resumes the coder with the answer and the hook's reason.

Every delivered answer brings the base first and records what it got:
`base_merged` (the base was merged, from and to), `base_current` (the
base is already in the branch) or `base_skipped` with its reason
(uncommitted changes, a merge in progress, a base that does not
resolve). The resumed turn's prompt ends with a `Base:` line saying the
same. A waiting verdict keeps `base_at_park`, the base commit the run
parked on.

The watch answers a parked run itself when the base changes its change:
on each tick, a waiting run with an undecided ask whose
`openspec/changes/CHANGE/` differs between `base_at_park` and the base
now, while the base is not in its branch, gets a decision by
`rule:base-changed` naming the commits and paths, delivered as any
recorded answer. One such answer per run and base commit, recorded as a
`base_changed` event; `loop: [base_changed_answer: false]` turns it off.

The loop never uses a marker or note subject outside printable ASCII:
it takes the next one, else the change's title and the task id, and the
task's `closed` event names each subject it dropped.

## Settings

The loop reads its settings from `loop: [...]` in `.gatehouse.exs`
(`Lagrange.Loop.Config`). Among them:

| Setting | Default | What it does |
|---|---|---|
| `config_dir:` | `~/.claude` of the loop's user | The `CLAUDE_CONFIG_DIR` of the default account: its turns, its limit holds, its skills and its sign-in check read it, never the caller's variable (`coding-loop/FR-471`). A host profile's `accounts:` name their own dirs. |
| `limit_wait:` | `1800` | Seconds an account is held after a usage limit or a failed sign-in. |

### Standing decisions

The decisions the owner leaves to the loop sit under `loop: [standing:]`;
unset, every ask goes to a person or the orchestrator as before.

| Key | Values (default) | Effect |
|---|---|---|
| `standing: [overflow:]` | `:split`, `:ask` (`:ask`) | `:split`: an overflow that would park for a split or a choice is split by a planner turn whose subtasks the plan check accepts |
| `standing: [base_moved:]` | `:merge`, `:ask` (`:ask`) | `:merge`: a base conflict no rule resolves gets one agent turn per base commit, gated by the commit gate |
| `standing: [reserve:]` | blast radii (`[:critical]`) | changes of these radii keep every ask |
| `standing: [split_depth:]` | whole number, 1 or more (`2`) | an overflow this many levels below the task first split keeps the ask |

Each decision appends a `standing_decided` row to the host's verdict stream.
