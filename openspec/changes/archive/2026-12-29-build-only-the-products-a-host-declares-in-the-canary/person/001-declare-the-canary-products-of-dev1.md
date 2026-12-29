Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# In `dev-server-host`, `ops/ansible/inventory/group_vars/all/loop.yml`, add `lagrange_loop_canary_products: [reelsberry]` (the products dev1 built before; add RESHER when it is a canary product), converge the loop host, start one prepush and read its `canary:` lines. Axonn must print `not on this host; checked by ...`. No Axonn source, mirror or key goes on dev1.

Task 3.1 of tasks.md.
