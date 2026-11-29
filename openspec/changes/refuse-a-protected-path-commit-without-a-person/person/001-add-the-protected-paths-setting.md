Recommended: commit it once task 1.2 of this change is on main
Blast-radius: coupled
Command: git commit -m "Protect the guard's paths in git" --trailer "Approved-By: person"

# Add the protected paths setting

`.gatehouse.exs` is itself a protected path, so the setting is a person's commit. Add `protected: [paths: ["config/readonly_paths.txt", ".githooks/**", ".claude/hooks/**", "packages/gatehouse/priv/githooks/**"]]` to `.gatehouse.exs`, run `mix precommit`, and commit with the `Approved-By: person` trailer. Then tick task 2.1 and add a `Done: <YYYY-MM-DD> <who>` line here.

Task 2.1 of tasks.md.
