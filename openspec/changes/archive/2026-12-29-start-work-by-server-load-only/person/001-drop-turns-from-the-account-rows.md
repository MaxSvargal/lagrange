Recommended: run it right after this change's task 1.2 lands, before the loops on 130 restart on it: the new loop refuses a host profile row that names `turns`
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop

# Drop the per-account turns on 130

In the dev-server-host repository, edit `ops/ansible/inventory/group_vars/all/loop.yml`: in `lagrange_loop_claude_accounts`, delete the `turns:` key of every row (dev1 `turns: 10`, dev2 `turns: 20`) and keep `name`, `user` and `as_user` as they are. Run `mix host.converge --check --host loop`: the diff shows the host profile `~dev1/.config/lagrange/loop_host.exs` losing `turns:` on both rows and no `mix lagrange.loop limits` task, and nothing else. Converge. Then, as dev1 in `~/loops/lagrange`, run `mix lagrange.loop limits --turns none` once and check `mix lagrange.loop limits` prints the default line. Record the result under task 2.2, tick it, and add a `Done: <YYYY-MM-DD> <who>` line here.

Task 2.2 of tasks.md.

Done: 2026-12-29 orchestrator: no row names `turns:` any more and 130 runs no loop, so nothing was converged.
