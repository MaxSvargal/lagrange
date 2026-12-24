## Decisions

- **Extend `Gatehouse.HotfixLand`, no second lander.** It is the one landing that ships with the `gatehouse` package, so every product has it. A run with no branch keeps its steps; only its retry is new.
- **Merge with `--no-ff`.** Rewriting generated files amends a merge at `HEAD`; on a fast-forwarded lane it would write a commit beside the lane's own.
- **Repairs come from the product's settings.** `merge_writers:` and the formatter's own inputs decide; the lander holds no list of paths.
- **The lock is a pid file in the git common directory**, the one the hand-back slots use: worktrees share it, and a dead holder's is taken over.
- **A skipped branch exits 9 after the others landed**, so a caller that reads only the status still sees it.
- **The heavy check cannot undo a landing.** Its queueing prints a line and never changes the exit status.
