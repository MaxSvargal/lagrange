## ADDED Requirements

### Requirement: `sandbox/FR-1593` — an open merge does not take a site down at its next start

When the platform starts or restarts an application that runs from its workspace, and the workspace is in the middle of a merge with a conflicted file that still holds a conflict marker, the platform SHALL run the environment's proven commit, or the workspace's last commit when no commit is proven or the proven one is gone. The site SHALL answer on the same address, and the workspace's files and its merge SHALL stay as they were. The first start or restart after no conflicted file holds a marker SHALL run the workspace again.

#### Scenario: a restart during an open merge {#sandbox/FR-1593/S1}
- **GIVEN** an environment with a proven commit, served from its workspace, whose merge left a conflict marker in one file
- **WHEN** its application is restarted
- **THEN** the application runs the proven commit on the sandbox's service port
- **AND** the conflicted file still holds its markers and the merge is still in progress

#### Scenario: no version is proven yet {#sandbox/FR-1593/S2}
- **GIVEN** the environment of S1 with no proven commit
- **WHEN** its application is started
- **THEN** the application runs the workspace's last commit, which holds no marker

#### Scenario: the merge is resolved {#sandbox/FR-1593/S3}
- **GIVEN** the environment of S1 running its proven commit, whose conflicted file has since been resolved
- **WHEN** its application is restarted
- **THEN** the proven commit's process is stopped and the application runs the workspace

#### Scenario: a published slot is not changed {#sandbox/FR-1593/S4}
- **GIVEN** an environment whose published slot serves, with the open merge of S1 in its workspace
- **WHEN** its application is restarted
- **THEN** the published slot is started as before and no other version is checked out

### Requirement: `sandbox/FR-1594` — the person sees that the proven version stands in for an open merge

While a site runs the commit of `sandbox/FR-1593` in place of its workspace, the site facts the platform gives its organization SHALL name that commit and the conflicted files. Site facts SHALL name neither when the site runs its workspace or a published slot.

#### Scenario: the facts name the open merge {#sandbox/FR-1594/S1}
- **GIVEN** the environment of `sandbox/FR-1593/S1` after its restart
- **WHEN** a member of its organization reads the site facts
- **THEN** they name the proven commit and the path of the conflicted file

#### Scenario: a resolved merge leaves the facts {#sandbox/FR-1594/S2}
- **GIVEN** the environment of `sandbox/FR-1593/S3` after its restart
- **WHEN** the site facts are read
- **THEN** they name no open merge
