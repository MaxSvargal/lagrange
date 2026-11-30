## ADDED Requirements

### Requirement: `deployment/FR-1577` - a host's object store data is on an encrypted volume

The `objects` role SHALL keep Garage's data and metadata directories on a LUKS2 volume whose key file is a host
secret that the escrow holds and that a converge never regenerates. The volume SHALL open at boot without a person
unless the host's inventory asks for a manual unlock. The role SHALL refuse to start Garage when its home directory is
not on an opened encrypted volume, naming the directory.

#### Scenario: Garage writes to the encrypted volume {#deployment/FR-1577/S1}
- **GIVEN** a converged host with the `objects` role
- **WHEN** an object is put through the S3 API
- **THEN** Garage's home is a mount of a `crypt` device, and the object's bytes are not found in the volume's backing file or device

#### Scenario: a plain home is refused {#deployment/FR-1577/S2}
- **GIVEN** a host whose Garage home is a plain directory
- **WHEN** the role converges
- **THEN** the converge fails before Garage starts, naming the directory, and nothing is written to it

#### Scenario: the key survives a restore {#deployment/FR-1577/S3}
- **GIVEN** a host restored from its escrow
- **WHEN** the role converges
- **THEN** the volume opens with the escrowed key and no new key is generated
