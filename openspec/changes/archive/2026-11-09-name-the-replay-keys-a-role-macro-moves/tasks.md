## 1. The replay keys step

- [x] 1.1 Write `engine/FR-605/S1` to `S3` first in `ops/test/replay_keys_test.exs`, then add `Ops.ReplayKeys` and the `replay_keys` precommit step; verify S1 to S3. Oracle: comparing line hunks instead of `quote` bodies fails S3's formatting case.
