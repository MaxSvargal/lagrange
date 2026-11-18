Recommended: read the raw stream events of the 09:55Z turns on dev1, then answer design Q1
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Find what signed the agent CLI out after the 2026-11-13 converge

Task 3.1 of tasks.md. The credentials and marketplace evidence is
already recorded in design Q1: neither account's `.credentials.json`
changed after 06:26Z, and the converge rewrote only
`plugins/known_marketplaces.json`. What is left is the raw events of the
coder turns at about 09:55Z on dev1 and dev2: whether they carry
`"error": "authentication_failed"` or the text "Not logged in". Write
what you find into design.md under Q1, or write that no cause was found.
