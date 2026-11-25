## MODIFIED Requirements

### Requirement: `coding-loop/FR-404` - loop hosts are a person's setting outside the repository

`mix lagrange.loop hosts add NAME SSH_TARGET --dir PATH [--default]`,
`hosts [--json]`, `hosts check [NAME] [--json]` and `hosts remove NAME`
SHALL keep the loop hosts of the current product in a user-scope file
(`$XDG_CONFIG_HOME/lagrange/hosts.json`, else
`~/.config/lagrange/hosts.json`), keyed by the product's origin URL, or
its root path when it has no origin. `LAGRANGE_HOSTS` SHALL override the
file for one process. The commands SHALL write no host address, user
name, key, password or token into any file under the product's root, and
the file SHALL hold no key, password or token. `hosts check` SHALL run
one read-only SSH command per host with a connect timeout of 10 s and
report each host as `ready`, `no_loop`, `unreachable` or `denied`, with
the versions of Lagrange and of the harness CLIs the host has, the loop
service state, the gate seats and the staging target for a `ready` host,
and the command that installs the loop (`mix lagrange.host.playbook`)
for a `no_loop` host.
When `Gatehouse.Estate.locate/1` (`deployment/FR-492`) finds an estate
that declares the current repository, `hosts` and `hosts check` SHALL list
the repository's estate host under its estate name, with its SSH target
`USER@ADDRESS` and the directory `LOOPS/REPO`, and SHALL name a
`hosts.json` entry of the same product as shadowed; `hosts add` and
`hosts remove` SHALL refuse for that repository, naming the estate file to
edit, and write nothing.

#### Scenario: a host is recorded outside the product {#coding-loop/FR-404/S1}
- **GIVEN** a product checkout with an origin URL and an empty config directory
- **WHEN** `hosts add main dev@example.test --dir /srv/p --default` runs
- **THEN** the user-scope file holds the entry under the origin URL, `hosts --json` lists it as the default, and no file under the product's root changed

#### Scenario: two clones share their hosts {#coding-loop/FR-404/S2}
- **GIVEN** a host recorded from one clone of a product
- **WHEN** `hosts --json` runs in a second clone with the same origin URL
- **THEN** it lists the same host

#### Scenario: a host's state is reported, not guessed {#coding-loop/FR-404/S3}
- **GIVEN** three hosts whose scripted SSH answers are a loop status, a shell with no `lagrange.loop` task, and a connection refusal
- **WHEN** `hosts check --json` runs
- **THEN** they are `ready` with their versions and seats, `no_loop` naming `mix lagrange.host.playbook`, and `unreachable` with the refusal's first line

#### Scenario: no secret reaches the file {#coding-loop/FR-404/S4}
- **GIVEN** `hosts add` called with an SSH target that holds a password (`user:secret@host`)
- **WHEN** the command runs
- **THEN** it refuses, writes nothing, and says to use an SSH key or an alias of the SSH config

#### Scenario: the estate's host wins for a repository it declares {#coding-loop/FR-404/S5}
- **GIVEN** a pointer naming an estate that declares the current repository `shop` on host `dev` (`address: "host.test"`, `user: "op"`, `loops: "/home/op/loops"`), and a `hosts.json` entry `old` for the same product
- **WHEN** `hosts --json` runs, then `hosts add other op@other.test --dir /srv/p`
- **THEN** the first lists `dev` with `op@host.test` and `/home/op/loops/shop` and names `old` as shadowed; the second exits non-zero naming the estate file, and `hosts.json` is unchanged
