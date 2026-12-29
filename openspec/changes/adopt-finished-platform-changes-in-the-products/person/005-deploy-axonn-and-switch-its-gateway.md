Recommended: run it once, after Axonn's `deploy-axonn-with-the-framework-scripts` 1.1 pins a Lagrange commit that carries `deploy-every-product-with-the-framework-scripts` and `lagrange-hosting-owns-its-gateway`, so one run closes this task and 11.1
Blast-radius: critical
Command: cd ~/Documents/Projects/axonn-elixir && mix host.deploy && mix host.gateway && mix host.status

# Deploy Axonn with the framework scripts and switch its gateway

Task 8.1 of tasks.md, and Axonn's `deploy-axonn-with-the-framework-scripts` 4.1. Axonn's inventory names one host, `axonn-prod` (130.17.18.224), which also serves Reelsberry, so this is a production deploy and only a person runs it.

Before: `git -C ~/Documents/Projects/axonn-elixir ls-files 'ops/host/*.sh'` prints nothing, and the pin in Axonn's `mix.lock` is a Lagrange commit at or after the archive of `deploy-every-product-with-the-framework-scripts`.

Run the command above, then read the result:

    ssh max@130.17.18.224 readlink /opt/axonn/gateway/current
    ssh max@130.17.18.224 lagrange-status
    ssh max@130.17.18.224 "sudo journalctl --since '-1h' --no-pager | grep -c 'remaining connection slots are reserved'"

Verify: the link names the gateway release the lock pins, every `lagrange-status` line is `ok`, and the count is 0. Then tick 8.1 with the three outputs under it, and add a `Done: <YYYY-MM-DD> <who>` line here.
