Recommended: decide it at the next converge of 130; its loops moved to 178, so nothing waits on this file
Blast-radius: contained
Command: mix host.converge --check --host loop

# Converge the health collector of 130

Read `ls /run/lagrange-health` on 130. On 2026-12-29 it held `agents-host.txt` and no `checkload-*.txt`, because 130 runs no loop and names no check host. If a loop runs there again, converge the `loop_host` role on it and read the directory once more. Then tick task 114.1, and add a `Done: <YYYY-MM-DD> <who>` line here.

Task 114.1 of tasks.md.
