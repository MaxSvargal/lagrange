Recommended: decided by the orchestrator 2026-11-24: today's two accounts of 130 only, `never: ["axonn"]` on dev1, one Axonn exception entry naming one dev1 account, at most half its `turns`, with an end date
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Write `accounts:` (today's two accounts of 130), the `harness:` rows, `never:` (Axonn on dev1) and one `exceptions:` entry (one named dev1 account, an end date) into the fleet file, converge each harness host, and sign each listed account in on each host it is listed for. Verify with `mix host.fleet hosts --json` that every account is signed in where the file says.

Task 4.1 of tasks.md.
