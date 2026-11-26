## ADDED Requirements

### Requirement: `testing/FR-1547` - a package build rebuilds the dependents of a moved dependency

Before it compiles a directory that has its own build, the gate SHALL make Mix rebuild each Hex package of that build whose
dependency, direct or through others, has a built version other than the lock's or was compiled after it. When it marked a
package, it SHALL compile the directory itself whole. A build with no such package SHALL keep every stamp.

#### Scenario: a moved dependency rebuilds its dependents {#testing/FR-1547/S1}
- **GIVEN** a package build with `a` 1.0 and `b`, whose lock row lists `a`, and a lock that names `a` 1.1
- **WHEN** the directory compiles
- **THEN** the scm stamp of `b` was removed before the compile and the compile ran with `--force`

#### Scenario: a half raised build is found {#testing/FR-1547/S2}
- **GIVEN** a package build where `a` already has the lock's version and a stamp newer than that of `b`
- **WHEN** the directory compiles
- **THEN** the scm stamp of `b` was removed before the compile

#### Scenario: an unmoved lock removes nothing {#testing/FR-1547/S3}
- **GIVEN** a package build whose versions are the lock's and whose stamps follow the dependency order
- **WHEN** the directory compiles
- **THEN** every stamp is kept and the compile ran without `--force`

#### Scenario: the gettext extract runs after the marking {#testing/FR-1547/S4}
- **GIVEN** a package directory with its own build where `a` has a built version other than the lock's and `b` lists `a`
- **WHEN** the `gettext` step extracts that directory's catalogue
- **THEN** the scm stamp of `b` was removed before the extract's `mix` ran
