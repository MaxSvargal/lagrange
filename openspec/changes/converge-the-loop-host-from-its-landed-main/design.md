## Decisions

### D1. The host pulls; no key to root leaves it

The hook of the named mirror writes the landed sha into `STATE/request/sha`. A systemd path unit of root starts a oneshot service that reads it. No account gains a `sudo` rule and no ssh key to root exists. Alternative: a `sudo` rule for the loop owner that runs the play. Rejected: the loop owner's agents could then pass their own roles.

### D2. What root trusts

Root takes from the request a hex sha and nothing else, checks that the mirror's main holds it and that it descends from the converged commit, and unpacks only `packages/*/priv/ansible` and `services.env` of it into its own directory. The playbook, the inventory, the collections and the values are root's copy, left by an operator's converge. Only the loop owner writes the request directory, so a push by another account of the loop group asks for nothing; its commit goes out with the owner's next landing.

### D3. One mechanism

The run is the same `ansible-playbook` call `LagrangeHost.converge/3` makes, with `ansible_connection=local`. It needs no Elixir build on the host, so a broken build of the platform does not stop the delivery of its fix. The request, the path unit and the verdict row follow `lagrange-canary` and `lagrange-prepush`.

### D4. Failures are seen, not repaired

A refused sha or a failed play ends in a red `converge` row and exit 1. The failed system unit becomes an alert item within one health pass (`coding-loop/FR-1616`). `done` moves only after a green run, so the next landing runs the play over the same difference again. An automatic run of the previous roles would be a second play over a half-converged host; it is left out.

### D5. Off by default

`lagrange_loop_self_converge` is empty in the role. A host repository names the mirror. An empty name stops the path unit.

## Risks

- A play that restarts the loop's own units while a run works: the same as an operator's converge does today; this change adds no restart.
- The landed role needs a new inventory value: the play fails, the alert names the task, and an operator converges with the value.
