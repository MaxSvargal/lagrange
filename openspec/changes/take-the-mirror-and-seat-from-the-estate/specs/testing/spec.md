## MODIFIED Requirements

### Requirement: `testing/FR-1285` - a host prepush pass is imported from the checkout its run used

`mix gatehouse.passed.import <gate> <commit> --from-prepush <host>` SHALL take as `<host>` an SSH target or the name of an estate host (`deployment/FR-491`), which it SHALL resolve to `USER@ADDRESS`. It SHALL ask the host for the checkout of the run of `commit` through `lagrange-prepush --checkout <short sha>` and SHALL then import from `<host>:<that checkout>` as `testing/FR-1111` does. When the host's helper has no `--checkout` and an estate declares the repository's seats on that host, it SHALL read the ledger of each declared seat clone in one SSH command and import from the one whose ledger holds the commit's row and tree. When neither names a checkout it SHALL exit 1 naming the command, its output and the seat clones it read, and write nothing. The handback (`testing/FR-1211`) SHALL import the same way.

#### Scenario: a pass written on seat 2 {#testing/FR-1285/S1}
- **GIVEN** a clean checkout at commit C and a fake ssh where `lagrange-prepush --checkout` prints `/h/prepush/demo-2` and only `/h/prepush/demo-2/_build/prepush.passed` holds the row for C and its tree
- **WHEN** `mix gatehouse.passed.import prepush C --from-prepush dev@host` runs
- **THEN** it exits 0, the local record holds the row with `from:dev@host`, and the fake ssh never read `/h/prepush/demo/_build/prepush.passed`

#### Scenario: the host names no checkout {#testing/FR-1285/S2}
- **GIVEN** a fake ssh where `lagrange-prepush --checkout` exits 2, and no estate
- **WHEN** the import runs
- **THEN** it exits 1 naming `lagrange-prepush --checkout` and the local record is unchanged

#### Scenario: the handback follows the seat {#testing/FR-1285/S3}
- **GIVEN** a host seam whose prepush exits 0 on seat 2 and whose `--checkout` prints the seat 2 clone holding the pass, while the configured path holds none
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the verdict under the merged tree is `ok`, not `pending-heavy`

#### Scenario: an estate host name and a helper without `--checkout` {#testing/FR-1285/S4}
- **GIVEN** an estate declaring host `dev` (`address: "host.test"`, `user: "op"`, `prepush: [dir: "/h/prepush", seats: 2]`) and repository `demo` with `prepush: true`, a clean checkout at commit C, and a fake ssh where `lagrange-prepush --checkout` exits 2 with `unknown option` and only `/h/prepush/demo-2/_build/prepush.passed` holds the row for C
- **WHEN** `mix gatehouse.passed.import prepush C --from-prepush dev` runs
- **THEN** the fake ssh was called with `op@host.test`, it exits 0, and the local record holds the row with `from:op@host.test` and the seat `demo-2`
