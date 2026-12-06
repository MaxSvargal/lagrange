## 1. Record the peak of each part

- [ ] 1.1 Write `testing/FR-2046/S1` and `S2` first, then record each lane's peak by lane name and partition count in `Gatehouse.Tests.Store` beside the `:peak` tier, killed lanes included.

## 2. Size an unpinned count from the record

- [ ] 2.1 Write `testing/FR-2047/S1` to `S4` first, then take the larger of `:auto` and the recorded count in `Gatehouse.Tests.Lanes.full_run_partitions/2`.

## 3. Report a sizing fault

- [ ] 3.1 Write `testing/FR-2048/S1` to `S3` first, then add the near-cap warning and the two-half rerun of a green part killed at the cap.
