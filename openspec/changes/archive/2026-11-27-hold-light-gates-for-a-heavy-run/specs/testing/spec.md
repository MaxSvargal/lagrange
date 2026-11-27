## ADDED Requirements

### Requirement: `testing/FR-1452` - a seat on this machine is not asked over ssh

The remote seats of a checkout (`testing/FR-1347`, `testing/FR-1437`) SHALL
leave out every seat whose host, after any `user@`, names the machine the
gate runs on: its hostname or the hostname's first label, `localhost`, or
an address of one of its interfaces. That machine is already the local seat,
so it SHALL NOT be asked over ssh as a remote one. A seat on another host
SHALL stay.

#### Scenario: the handback seat on this machine is dropped {#testing/FR-1452/S1}
- **GIVEN** a `handback:` host `dev1@HOST`, where HOST is this machine's hostname, and a host-file seat on another host
- **WHEN** the gate reads the remote seats
- **THEN** only the other host's seat is listed, and with a `handback:` host on another machine both are

#### Scenario: an address of this machine is dropped {#testing/FR-1452/S2}
- **GIVEN** seats at `dev1@127.0.0.1`, `dev1@localhost`, `gate@[::1]` and one on another host
- **WHEN** the gate reads the remote seats
- **THEN** only the seat on the other host is listed
