## ADDED Requirements

### Requirement: `deployment/FR-1942` - a deploy merges the serving commit it lacks

`mix host.deploy` SHALL read the serving commit from the host's `release` status item. Before any push, when HEAD does
not contain that commit, it SHALL fetch the commit from the deploy remote's `refs/deployed/<host>`, merge it into HEAD,
deploy the merge, and print the merged commits. On a conflict it SHALL abort the merge, leave the checkout as it was,
and refuse, naming the conflicting files and the serving commit. A serving commit it cannot fetch SHALL refuse, named as
unknown. `--replaces SHA` SHALL deploy HEAD unmerged when `SHA` is the serving commit, and SHALL refuse any other `SHA`.
A host serving nothing and `--dry-run` are not checked; `--allow-unmerged` does not skip the merge.

#### Scenario: a hotfix that is live is merged into the next deploy {#deployment/FR-1942/S1}
- **GIVEN** a host serving A, published at `refs/deployed/<host>`, and a checkout whose HEAD B lacks A and merges with it
  cleanly
- **WHEN** `mix host.deploy`, with or without `--allow-unmerged`, runs
- **THEN** HEAD is a merge of B and A, the host serves it, and the output names the commits in `B..A`

#### Scenario: a conflict or an unknown serving commit refuses {#deployment/FR-1942/S2}
- **GIVEN** a host serving A, and a HEAD B whose merge with A conflicts, or an A that the deploy remote does not hold
- **WHEN** `mix host.deploy` runs
- **THEN** it raises before any push, naming A and the conflicting files or A as unknown; HEAD is still B, the working
  tree unchanged, and the host still serves A

#### Scenario: a HEAD that contains the serving one, or a host serving nothing, deploys as it is {#deployment/FR-1942/S3}
- **GIVEN** a host serving A and a HEAD B that contains A, or a host serving nothing
- **WHEN** `mix host.deploy` runs
- **THEN** it deploys B without a merge

#### Scenario: naming the serving commit replaces it {#deployment/FR-1942/S4}
- **GIVEN** a host serving A and a HEAD B that lacks A
- **WHEN** `mix host.deploy --replaces A` runs, or `--replaces C` for a commit C that is not A
- **THEN** the first deploys B as it is; the second raises naming A

### Requirement: `deployment/FR-1943` - a deploy publishes what it made live

After a cutover succeeds, `mix host.deploy` SHALL push the deployed commit to `refs/deployed/<host>` on the deploy
remote, replacing the ref. A failed push SHALL fail the task's report naming the ref, while the release stays live.

#### Scenario: the live commit is fetchable by the next deployer {#deployment/FR-1943/S1}
- **GIVEN** a deploy of B from a branch the deploy remote does not hold
- **WHEN** the cutover succeeds
- **THEN** the deploy remote's `refs/deployed/<host>` names B, and a fresh clone can fetch B through it

#### Scenario: a refused push is reported {#deployment/FR-1943/S2}
- **GIVEN** a deploy remote that refuses the push
- **WHEN** the cutover succeeds
- **THEN** the report fails naming `refs/deployed/<host>`, and the host serves B

### Requirement: `deployment/FR-1944` - a live change trunk lacks is reported

`mix host.deploy` SHALL end with a `warn` line naming the live commits that the deploy remote's default branch lacks.
`mix host.status` SHALL report the same as a `warn` item, with merging them into that branch as its next step. When the
branch contains the serving one, neither reports it.

#### Scenario: a hotfix off trunk shows in status {#deployment/FR-1944/S1}
- **GIVEN** a host serving B, published at `refs/deployed/<host>`, and a deploy remote default branch that lacks B
- **WHEN** `mix host.deploy` ends or `mix host.status` runs
- **THEN** each prints a `warn` naming the commits in `main..B` and merging them; once main contains B, neither does

## MODIFIED Requirements

### Requirement: `deployment/FR-312` - a deploy refuses a HEAD the default branch lacks

`mix host.deploy` SHALL fetch the default branch of the remote that `deploy_remote` in `ops/host.exs` names, `origin`
when it names none. It SHALL take that branch from `REMOTE/HEAD`, or else from the branch
`git ls-remote --symref REMOTE HEAD` names. Before any push, it SHALL refuse a HEAD that branch does not contain,
naming the HEAD, the remote, the branch and the fix; `--allow-unmerged` SHALL deploy it anyway. An unknown default
branch or a failed fetch SHALL refuse, naming why. A checkout without that remote, and `--dry-run`, are not checked.

#### Scenario: an unmerged HEAD is refused {#deployment/FR-312/S1}
- **GIVEN** a checkout whose HEAD is one ahead of the default branch of its deploy remote, which `REMOTE/HEAD` or
  `ls-remote` names, or whose default branch is unknown, or whose fetch fails
- **WHEN** `mix host.deploy` runs
- **THEN** it raises naming the HEAD, the remote, the branch, merging and pushing, and `--allow-unmerged`, or naming why

#### Scenario: the flag, a merged HEAD, no origin or a dry run deploys {#deployment/FR-312/S2}
- **GIVEN** the same checkout
- **WHEN** `mix host.deploy --allow-unmerged` runs, HEAD is pushed to the deploy remote's default branch first, detached
  or not, the remote is removed, or `--dry-run` is passed
- **THEN** the deploy runs

#### Scenario: the deploy remote names the checked remote {#deployment/FR-312/S3}
- **GIVEN** `ops/host.exs` with `deploy_remote: "ci"` and a HEAD merged into `ci`'s default branch but not `origin`'s
- **WHEN** `mix host.deploy` runs
- **THEN** the deploy runs; with `deploy_remote` unset it is refused naming `origin`
