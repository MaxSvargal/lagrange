Recommended: use axonn-stage.io for staging, then run the commands from Axonn's host repository after tasks 1 to 4 land
Blast-radius: contained
Command: mix host.converge --check; mix host.converge; mix host.deploy --instance axonnstage --json; mix host.promote --from axonnstage --to axonn

# Stand up Axonn's staging and promote once

Task 6.1 of tasks.md. Pick the staging domain, add the `axonnstage` row (`release: axonn`, `environment: staging`, the domain as its `base_domain`, `basic_auth: true`) and its DNS, converge, deploy staging, then promote it to production by hand and record the digest staging served and the digest production serves after the promotion in the design. Add a `Done: <YYYY-MM-DD> <who>` line here when both digests are recorded.
