## ADDED Requirements

### Requirement: `gates/FR-1582` — a built-in step refuses large binaries outside the allowlist

The built-in `:large_files` gate step SHALL refuse a staged change that adds or grows a binary file to more than 512 KiB, or any file to more than 2 MiB, unless the file's path is listed in the product's large-file allowlist, and its fix line SHALL name the site media publish task (`assets/FR-026`).

#### Scenario: a large picture is refused {#gates/FR-1582/S1}

- **WHEN** a staged change adds a 600 KiB `.webp` file that the allowlist does not name
- **THEN** the step fails, naming the file, its size and `mix lagrange.site_media.publish`

#### Scenario: an allowlisted fixture passes {#gates/FR-1582/S2}

- **WHEN** a staged change modifies a 2 MiB fixture whose path the allowlist names
- **THEN** the step passes

#### Scenario: a large text file under the binary limit passes {#gates/FR-1582/S3}

- **WHEN** a staged change adds a 900 KiB HTML document
- **THEN** the step passes
