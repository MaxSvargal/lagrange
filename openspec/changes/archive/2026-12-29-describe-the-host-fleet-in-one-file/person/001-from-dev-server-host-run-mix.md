Recommended: yes, once tasks 1.1 to 1.4 land
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# From `dev-server-host`, run `mix host.fleet add` for 130, 178 and 217 in that order, then drop the hand `forward`/`forward_key` rows and hand keys from the three host repositories and converge each twice. Verify a push to 130's lagrange mirror reaches 178 and 217 and the second converges change nothing. {no-behavior: a recorded run on real hosts; the logic is graded by 1.1 to 1.4}

Task 2.1 of tasks.md.
