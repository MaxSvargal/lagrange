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
