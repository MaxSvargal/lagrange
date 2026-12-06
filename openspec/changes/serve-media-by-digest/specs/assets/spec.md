## ADDED Requirements

### Requirement: `assets/FR-026` — site media is named by its digest, fetched at deploy, served publicly and copied between hosts

A product's site media SHALL be named in its build by a manifest of path, sha256 and size, with the bytes left out of the repository, and the platform SHALL store each file once under a key derived from its sha256 (`assets/FR-001`). Each deploy and each setup SHALL fetch every file the manifests name that the host's cache lacks, trying in order the file the build carries, the host's own store, and another host's public media address. It SHALL keep a file only if its sha256 matches, and SHALL store into the host's own store every file it took from elsewhere. A file no source holds SHALL be logged by path and digest, and the deploy SHALL go on. The host SHALL serve each cached file at `/site-media/<sha256>.<ext>` to anyone, with byte ranges (`assets/FR-018`) and a cache lifetime of one year marked immutable. Publishing a directory SHALL store every file before it writes the directory's manifest.

#### Scenario: a second deploy fetches nothing {#assets/FR-026/S1}

- **WHEN** the deploy fetches the site media twice with the same manifests
- **THEN** the second run reads no source and reports every file as cached

#### Scenario: a host with no copy fetches from another host and keeps it {#assets/FR-026/S2}

- **GIVEN** a host whose build, store and cache lack a file that another host serves at `/site-media/<sha256>.<ext>`
- **WHEN** that host fetches the site media
- **THEN** it serves the file at the same address, and its own store holds the file under its digest

#### Scenario: a build that still carries its files imports them {#assets/FR-026/S3}

- **GIVEN** a build whose media directory holds both its files and their manifest, and a store that lacks them
- **WHEN** the deploy fetches the site media
- **THEN** the store holds every file under its digest, and no other host is asked

#### Scenario: bytes that do not match their digest are refused {#assets/FR-026/S4}

- **GIVEN** a source that answers a file's digest with other bytes
- **WHEN** the host fetches the site media
- **THEN** neither the cache nor the store holds those bytes, and the log names the path and digest

#### Scenario: a film is served in ranges and cached for good {#assets/FR-026/S5}

- **WHEN** a browser requests bytes 0-99 of a cached film at `/site-media/<sha256>.<ext>`
- **THEN** the answer is `206` with those 100 bytes and `cache-control: public, max-age=31536000, immutable`

#### Scenario: a failed upload leaves the manifest as it was {#assets/FR-026/S6}

- **WHEN** publishing a directory fails on one file's upload
- **THEN** the directory's manifest is unchanged
