## ADDED Requirements

### Requirement: `testing/FR-1524` - the heavy queue routes a ticket by the commit it names

`mix gatehouse.heavy enqueue` SHALL accept `--kind KIND`, stored as the ticket's `kind`. A routed ticket that names `sha` and `repo` SHALL be packed from `repo` at `sha` over the newest base the seat holds, not from the working tree of its root, and a commit the seat's mirror already holds SHALL be sent by name with no bundle (`coding-loop/FR-770`). When a routed run ends, the queue SHALL run the ticket's end hook, if it names one, with the seat's name, the exit and the log path.

#### Scenario: a ticket is packed at its commit, not its working tree {#testing/FR-1524/S1}
- **GIVEN** a repository whose working tree has an uncommitted edit, a ticket `--kind prepush --sha C --repo REPO` with `C` the committed head, and a fake seat that records the tree it receives
- **WHEN** the queue routes and runs the ticket
- **THEN** the seat receives the tree of `C`, without the edit, and the ticket ends with the seat's exit

#### Scenario: a commit the seat holds is sent by name and the end hook runs {#testing/FR-1524/S2}
- **GIVEN** a fake seat whose mirror already holds commit `C`, and a ticket naming `C` and an end hook that appends its arguments to a file
- **WHEN** the queue routes and runs the ticket
- **THEN** no bundle is created, the seat is asked for `C` by name, and the hook file holds the seat's name, the exit and the log path
