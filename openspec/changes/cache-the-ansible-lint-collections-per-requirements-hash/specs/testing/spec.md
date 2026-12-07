## ADDED Requirements

### Requirement: `testing/FR-2049` - the lint installs collections once per requirements hash

`ops/scripts/ansible-lint.sh` SHALL install the collections of `requirements.yml` into one cache per user, keyed by the
hash of the file, through a fresh directory renamed into place, and SHALL point the tree's `.collections` at it. A run
whose hash is cached SHALL make no request to galaxy.ansible.com, in any tree.

#### Scenario: a second tree downloads nothing {#testing/FR-2049/S1}
- **GIVEN** a cache holding the current hash, and a fresh tree with no `.collections`
- **WHEN** the lint script runs with an `ansible-galaxy` that fails on any call
- **THEN** it links `.collections` to the cache and runs the lint, and `ansible-galaxy` was never called

#### Scenario: a changed requirements file installs once {#testing/FR-2049/S2}
- **GIVEN** a cache for the old hash
- **WHEN** `requirements.yml` changes and the script runs twice
- **THEN** `ansible-galaxy` was called once, into a directory named by the new hash, and the old tree is untouched
