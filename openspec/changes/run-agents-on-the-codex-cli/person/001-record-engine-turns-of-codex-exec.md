Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# On a host with `codex` 0.172 or later signed in with ChatGPT (`codex login status` says ChatGPT, and `codex exec -m MODEL "say ok"` answers), record under `packages/lagrange_model_access/test/fixtures/codex_cli/<version>/`: a turn that runs a shell command, edits a file, calls a stub MCP tool and ends with usage; a turn refused for the usage limit; a turn refused `model_not_in_accessible_catalog`; and the `auth.json` keys (not values) before and after a forced refresh. Verify each fixture parses as `codex exec --json` lines and names the CLI version. {no-behavior: recorded fixtures from a real CLI; graded by 2.2 and 3.1}

Task 2.1 of tasks.md. Found 2026-12-01: the operator's Mac runs codex 0.142.4 and every model tried is refused `model_not_in_accessible_catalog`; upgrade (`npm i -g @openai/codex` or `brew upgrade codex`) and check the ChatGPT plan first.
