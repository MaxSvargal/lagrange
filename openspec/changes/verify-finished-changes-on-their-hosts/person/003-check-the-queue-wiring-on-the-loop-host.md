Recommended: run it once lane `heavy-turns` is on main, together with `take-heavy-run-turns-across-a-hosts-products/person/001`
Blast-radius: coupled
Command: mix host.converge --check --host loop && mix host.converge --host loop && mix host.converge --host loop

# Check and converge the heavy-run queue's wiring on the loop host

From the host repository, with the main checkout's `.env` sourced, run `mix host.converge --check --host loop`. Verify the diff shows `heavy.slice` in each loop account's `~/.config/systemd/user`, with a queue command declared (`lagrange_loop_prepush_queue`) the `gatehouse-heavy-boot.service` user unit and its `default.target.wants` link, the new `lagrange-prepush` and nothing else unexpected. Then converge, and converge again: the second run reports `changed=0`. Record the result under task 2.1 and tick it, then add a `Done: <YYYY-MM-DD> <who>` line here.

Task 2.1 of tasks.md.
