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

## Settings

The loop reads its settings from `loop: [...]` in `.gatehouse.exs`
(`Lagrange.Loop.Config`). Among them:

| Setting | Default | What it does |
|---|---|---|
| `config_dir:` | `~/.claude` of the loop's user | The `CLAUDE_CONFIG_DIR` of the default account: its turns, its limit holds, its skills and its sign-in check read it, never the caller's variable (`coding-loop/FR-471`). A host profile's `accounts:` name their own dirs. |
| `limit_wait:` | `1800` | Seconds an account is held after a usage limit or a failed sign-in. |
