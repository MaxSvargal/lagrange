Recommended: run it once lane `heavy-turns` is on main: review the check's diff, converge, converge again
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Converge the host bound on the loop host

From the host repository, with the main checkout's `.env` sourced (`set -a; . <main checkout>/.env; set +a`), run `mix host.converge --check --host loop`. Verify the diff shows `PREPUSH_HOST_HEAVY_RUNS='1'` in each account's prepush settings, `~/.config/environment.d/60-lagrange-host-heavy.conf` for each loop account, the new `lagrange-prepush` and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Then, as `dev1`, `systemd-run --user --wait --pipe --quiet printenv GATEHOUSE_HOST_HEAVY_RUNS` prints `1`. Record the result under task 2.1 and tick it, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 2.1 of tasks.md.
