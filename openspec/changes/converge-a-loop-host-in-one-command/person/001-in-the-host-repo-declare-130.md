Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# In the host repo, declare `130.17.17.61` as `kind: :loop_host` with rows for `dev1`, `dev2`, `resher` and `lagrange` naming today's paths. Run `mix host.converge --check --host loop`, review the diff with the person (it shows the removal of the hand-made `/etc/apparmor.d/bwrap`, the stopped system `docker.service`, each account's rootless engine and a notice for each account's `~/.profile.loop`), remove any hand-installed regular file it names under `/usr/local/bin`, converge, run `mix host.probe --loop`, and converge again. Verify the probe has no `fail` row (its `bwrap` row is `ok`) but a signed-out CLI, that `ssh dev1@130.17.17.61 'cd ~/loops/lagrange && mix prepush'` passes the `lagrange_loop` suite, and the second converge reports `changed=0`. {no-behavior: a recorded run on a real host; the logic is graded by tasks 1 to 8}

Task 9.1 of tasks.md.
