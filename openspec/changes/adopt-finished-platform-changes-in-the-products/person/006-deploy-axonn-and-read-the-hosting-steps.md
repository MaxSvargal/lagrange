Recommended: the same single run as person/005-deploy-axonn-and-switch-its-gateway.md, which closes both tasks
Blast-radius: critical
Command: cd ~/Documents/Projects/axonn-elixir && mix host.deploy 2>&1 | tee /tmp/axonn-deploy.log && mix host.gateway && mix host.status

# Deploy Axonn and read the hosting steps in its log

Task 11.1 of tasks.md. Axonn's inventory names one host, `axonn-prod` (130.17.18.224), which also serves Reelsberry, so this is a production deploy and only a person runs it. Run it after Axonn pins a Lagrange commit that carries `lagrange-hosting-owns-its-gateway`.

Then read the result:

    grep -E 'gateway-build|gateway-upgrade|after_build|before_cutover' /tmp/axonn-deploy.log
    ssh max@130.17.18.224 readlink /opt/axonn/gateway/current
    ssh max@130.17.18.224 lagrange-status

Verify: the deploy log names `gateway-build.sh` (after the build) and `gateway-upgrade.sh` (before the cutover) from `lagrange_hosting`, the link names the gateway release the lock pins, and every `lagrange-status` line is `ok`. Then tick 11.1 with the outputs under it, and add a `Done: <YYYY-MM-DD> <who>` line here.
