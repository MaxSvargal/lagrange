Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Write `patches/pre-push.patch` that makes a manual push to `main` call `mix gatehouse.main_red status --check` and refuse a red head with the refusal of `gates/FR-012`, and leave it for a person to apply, as `speed-up-the-dev-loop` did for its hook. Done when the patch applies cleanly to `.githooks/pre-push` in a scratch copy and a fixture push to a red fixture remote is refused.

Task 4.3 of tasks.md.
