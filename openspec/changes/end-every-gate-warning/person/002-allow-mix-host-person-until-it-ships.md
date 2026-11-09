Recommended: allow `mix host.person` in the `prompt_names` allow list until 2026-11-20
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Allow `mix host.person` until add-a-person-to-the-host ships it

Task 4.1 of tasks.md. `prompt_names` becomes blocking, and
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/accounts_exist.yml:17`
names `mix host.person`, which `add-a-person-to-the-host` task 1.1
ships. The allow entry ends with
`make-the-principles-template-product-neutral`'s, on 2026-11-20.
