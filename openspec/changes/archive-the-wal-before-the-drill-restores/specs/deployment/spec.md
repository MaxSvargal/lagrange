## ADDED Requirements

### Requirement: `deployment/FR-254` - the restore drill recovers only from an archive that holds its restore point

After it creates a cluster's restore point and switches the WAL, the restore drill SHALL NOT start that cluster's recovery until `pg_stat_archiver.last_archived_wal` has reached the segment that holds the restore point. It SHALL wait at most `LAGRANGE_DRILL_ARCHIVE_WAIT_SECONDS` (default 300), and when the bound passes it SHALL fail naming the cluster, the segment, the restore point and the last archived segment, without starting recovery.

#### Scenario: the archiver is behind {#deployment/FR-254/S1}
- **GIVEN** a cluster whose archiver has shipped segment 3 when the drill switches the WAL at segment 4
- **WHEN** the drill waits for the archive
- **THEN** it returns once segment 4 is archived and recovery starts after that

#### Scenario: the segment never arrives {#deployment/FR-254/S2}
- **GIVEN** an archiver stuck at segment 3 and a bound of 30 seconds
- **WHEN** the drill waits for the segment holding the restore point
- **THEN** it fails within the bound naming the cluster, segment 4, the restore point and segment 3, and no recovery starts
