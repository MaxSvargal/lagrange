Recommended: none
Blast-radius: contained
Command: mix host.rehearse push_deploy, then add a `Done: <YYYY-MM-DD> <who>` line here

# On a machine with Lima and the Axonn source, run `mix host.rehearse push_deploy` from Axonn with its own scenario renamed away, on a Lima VM. Verify the verify play passes and its task list matches Axonn's scenario's. Oracle: a run with `gateway-switch.sh` stubbed to switch on a failing probe fails at `deployment/FR-091/S5`. A person's task: the run needs a Lima VM and the Axonn checkout, which the loop host does not have.

Task 2.1 of tasks.md.
