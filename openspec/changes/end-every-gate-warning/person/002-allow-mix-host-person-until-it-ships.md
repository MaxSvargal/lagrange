Recommended: allow `mix host.person` in the `prompt_names` allow list until 2026-11-20
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Allow `mix host.person` until add-a-person-to-the-host ships it

Task 4.1 of tasks.md. `prompt_names` becomes blocking, and
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/accounts_exist.yml:17`
names `mix host.person`, which `add-a-person-to-the-host` task 1.1
ships. The allow entry ends with
`make-the-principles-template-product-neutral`'s, on 2026-11-20.

## Decision

Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: allow `mix host.person` in the `prompt_names` allow list until `add-a-person-to-the-host` task 1.1 ships it, with the end date moved from the passed 2026-11-20 to 2027-01-31. Reason: the role text names a real step that is still to ship, and a blocking step must not refuse every commit meanwhile. The `.gatehouse.exs` entry is a person commit.
