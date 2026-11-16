Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# On the Axonn production host, converge the new role, run `axonn-backup-files-prune.service` once, and confirm `files-prune` reads ok in the status reader and `mix host.deploy` exits 0. Record the cleared lock's `signal=` line.

Task 3.1 of tasks.md.
