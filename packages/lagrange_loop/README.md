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
    mix lagrange.loop log [LOOP]
    mix lagrange.loop answer RUN TEXT

The loop keeps its runs, task runs and events in its own Postgres
database, `LAGRANGE_LOOP_DATABASE_URL`, default
`ecto://localhost/lagrange_loop`.

## Configuration

The `loop:` section of `.gatehouse.exs` holds the loop's settings. The
decisions the owner leaves to the loop sit under `loop: [standing:]`;
unset, every ask goes to a person or the orchestrator as before.

| Key | Values (default) | Effect |
|---|---|---|
| `standing: [overflow:]` | `:split`, `:ask` (`:ask`) | `:split`: an overflow that would park for a split or a choice is split by a planner turn whose subtasks the plan check accepts |
| `standing: [base_moved:]` | `:merge`, `:ask` (`:ask`) | `:merge`: a base conflict no rule resolves gets one agent turn per base commit, gated by the commit gate |
| `standing: [reserve:]` | blast radii (`[:critical]`) | changes of these radii keep every ask |
| `standing: [split_depth:]` | whole number, 1 or more (`2`) | an overflow this many levels below the task first split keeps the ask |

Each decision appends a `standing_decided` row to the host's verdict stream.
