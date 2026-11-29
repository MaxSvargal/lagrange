## MODIFIED Requirements

### Requirement: `testing/FR-1234` - a recorded verdict is judged against the mirror's base

A gate whose verdict is recorded or imported (`prepush`, `green`, a landing)
SHALL use as its base the mirror ref of the resolved base branch, after a
fetch of that remote no older than ten minutes, and SHALL say so in its base
line. The mirror ref SHALL be `MIRROR_REMOTE/BRANCH` when
`Gatehouse.Estate.locate/1` (`deployment/FR-492`) finds an estate that
declares the repository and the checkout has the remote the estate's
`remotes` names for the mirror (default `server`), with `BRANCH` the
repository's declared branch; otherwise it SHALL be the upstream ref of the
base branch. The base line SHALL name the source: `estate`, or `upstream`
together with the reason the estate was not used (no estate, repository
not declared, or the mirror remote missing, with `mix lagrange.platform
connect` as the step). It SHALL refuse before its first step, naming both
commits and the command that updates the branch, when the local base branch
is behind the mirror ref. When the fetch fails and the last fetch is older
than ten minutes it SHALL refuse naming the age; a base branch with no
mirror ref SHALL be used as today, and the base line SHALL say "no mirror".

#### Scenario: a stale local main {#testing/FR-1234/S1}
- **GIVEN** a checkout whose local `main` is `340c3fa6f` and whose `origin/main` after the fetch is `223b30960`, a descendant
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, naming both commits and `git -C ROOT fetch` followed by the fast-forward

#### Scenario: a fresh mirror {#testing/FR-1234/S2}
- **GIVEN** a checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the base line names `origin/main`, its commit and the fetch time, and the steps run

#### Scenario: the remote is unreachable {#testing/FR-1234/S3}
- **GIVEN** a fetch that fails and a last fetch 40 minutes old
- **WHEN** `mix prepush` starts
- **THEN** it refuses naming the 40 minutes and the remote

#### Scenario: the estate's mirror wins over an upstream on GitHub {#testing/FR-1234/S4}
- **GIVEN** an estate declaring repository `shop` with mirror remote `server`, a checkout of `shop` with bare repositories as `server` and `origin`, a local `main` equal to `server/main`, and `main` tracking `origin/main`, which is 667 commits behind
- **WHEN** `mix prepush` starts, then again after `server` is removed from the checkout
- **THEN** the first run's base line names `server/main` and `estate` and the steps run; the second names `origin/main`, `upstream`, the missing remote and `mix lagrange.platform connect`, and refuses as S1 does

### Requirement: `testing/FR-1211` - the handback's heavy tiers run on the loop host

The handback SHALL start `lagrange-prepush BRANCH SHA` on the prepush host
for the merged commit, wait for its exit file, run `mix gatehouse.passed.import
prepush SHA --from-prepush HOST` (`testing/FR-1285`), and record the verdict
`ok` only when the local checks and the imported pass both passed. The
prepush host SHALL be, when an estate declares the repository with
`prepush`, the estate host of the repository as `USER@ADDRESS` with its
seat clones `PREPUSH_DIR/REPO` and `PREPUSH_DIR/REPO-N` for each declared
seat after the first; otherwise the configured `handback: [host:, path:]`.
A `handback:` key SHALL override the estate's value of the same key, and
`handback: false` SHALL turn the host half off, so the verdict comes from
the local checks alone and the output says so. When the host cannot be
reached or does not hold the commit, it SHALL record `pending-heavy` and
print the commands that finish the run.

#### Scenario: both halves pass {#testing/FR-1211/S1}
- **GIVEN** a host seam whose prepush exits 0 and whose pass imports
- **WHEN** the handback runs
- **THEN** the verdict under the merged tree is `ok`

#### Scenario: the host is down {#testing/FR-1211/S2}
- **GIVEN** a host seam that refuses to connect
- **WHEN** the handback runs
- **THEN** the verdict is `pending-heavy` and the output names `lagrange-prepush` and `mix gatehouse.passed.import` with the commit

#### Scenario: the host comes from the estate {#testing/FR-1211/S3}
- **GIVEN** a repository with no `handback:` section, an estate declaring it with `prepush: true` on host `dev` (`address: "host.test"`, `user: "op"`, `prepush: [dir: "/home/op/prepush", seats: 2]`), and a host seam that records the targets it is called with
- **WHEN** the handback runs, then again with `handback: [host: "op@other.test"]`, then with `handback: false`
- **THEN** the first run calls `op@host.test` and may import from `/home/op/prepush/shop` or `/home/op/prepush/shop-2`; the second calls `op@other.test`; the third calls no host and its output names the local verdict and `handback: false`
