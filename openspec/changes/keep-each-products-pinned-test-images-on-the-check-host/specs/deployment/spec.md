## ADDED Requirements

### Requirement: `deployment/FR-1576` - the check host keeps each product's pinned test images and the reclaim spares them

A `lagrange_host` role SHALL take for each product a list of pins, each a `reference` and a `digest`, and after the role runs each digest SHALL be present on the host and SHALL answer to its reference: an image present under another name SHALL be tagged with the reference, and an absent one SHALL be pulled by digest. The role SHALL write the pins to a file the docker reclaim of `testing/FR-1502` reads, and the reclaim SHALL NOT remove an image whose digest or reference is on that file.

#### Scenario: an image under another name answers to its reference {#deployment/FR-1576/S1}
- **GIVEN** a pin `cgr.dev/chainguard/minio@sha256:D` and an image of digest D present only as `resher/minio-test`
- **WHEN** the role runs
- **THEN** the reference resolves to the image and no pull happened

#### Scenario: an absent digest is pulled {#deployment/FR-1576/S2}
- **GIVEN** a pin whose digest is absent
- **WHEN** the role runs
- **THEN** the image is pulled by digest and answers to the reference

#### Scenario: the reclaim spares a pin {#deployment/FR-1576/S3}
- **GIVEN** the free disk below the floor and a pinned image that is otherwise the oldest removable one
- **WHEN** the reclaim runs
- **THEN** the pinned image is kept and the next qualifying image is removed
