## ADDED Requirements

### Requirement: `deployment/FR-2021` - the forward log holds one line per forward and the refs it moved, and stays bounded

The `post-receive` hook the `loop_host` role writes for every mirror that forwards (`deployment/FR-303`, `deployment/FR-455`) SHALL write to `forward.log`, per forward, one line `TIME forward to URL pushed=N rejected=M exit=RC`, where N counts the refs the push created, updated, forced or deleted and M the refs it refused, followed by the `main held` line of `deployment/FR-443` when the hold applies, the porcelain line of each ref the push moved or refused, and the push's error output. A ref the target already holds (porcelain flag `=`) SHALL leave no line. Before it forwards, the hook SHALL check the size of `forward.log`: past 10 MB (10485760 bytes) it SHALL keep the newest 10 MB as `forward.log.1`, replacing any older copy, and start `forward.log` empty, so a mirror holds at most two log files of about 10 MB each. The hook SHALL still exit 0 whatever the forward or the rotation returns.

#### Scenario: an up-to-date ref leaves no line {#deployment/FR-2021/S1}
- **GIVEN** a converged mirror whose row forwards to a local bare repository, and `main` and `green` already forwarded
- **WHEN** a new branch is pushed to the mirror
- **THEN** the forward's record is its summary line with `pushed=1 rejected=0 exit=0` and the one line of the new branch, and no line names `main` or `green`

#### Scenario: a rejected ref leaves its line {#deployment/FR-2021/S2}
- **GIVEN** a converged mirror whose forward target refuses `refs/heads/main`
- **WHEN** `main` and a branch are pushed to the mirror
- **THEN** the summary line reads `pushed=1 rejected=1 exit=1`, the record holds the `!` line of `refs/heads/main` and the line of the branch, and the push to the mirror succeeds

#### Scenario: the log rotates past its bound {#deployment/FR-2021/S3}
- **GIVEN** a mirror whose `forward.log` is past 10 MB and an older `forward.log.1`
- **WHEN** `main` is pushed to the mirror
- **THEN** `forward.log.1` holds exactly the newest 10 MB of the old log, the older copy is gone, and `forward.log` holds only the new forward's record
