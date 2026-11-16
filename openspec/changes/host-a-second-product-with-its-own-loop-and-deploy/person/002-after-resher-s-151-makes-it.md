Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# After RESHER's 151 makes it a Lagrange product: add the `resher` tenant row and the dev server under the `platform` group, list the owner's RDP row in `lagrange_firewall_inbound`, converge with `--check` and then for real, and check that `/etc/resher/secrets` holds generated values and the repository holds none. Then RESHER's own inventory names the dev server and its loop config sets `staging: [host: "dev-server"]`. {no-behavior: a recorded run on a real host; the deploy is graded by `coding-loop/FR-045` and `FR-046`}

Task 2.2 of tasks.md.
