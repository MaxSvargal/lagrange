## 1. The peak

- [x] 1.1 Add `LagrangeHost.DockerDisk.one_at_a_time/2`. Verify: test keyed `testing/FR-935/S1`.
- [x] 1.2 Run the backups, pg_upgrade and three Molecule tests' containers inside it, with the Molecule timeouts at 30 minutes. Verify: samples of `docker ps -s` during `mix test.affected --gate` never show two of them at once, and the lowest free reading is at least the idle reading less 480 MB.
- [x] 1.3 Prove a full gate run from about 690 MB free. Verify: `mix test.affected --since origin/main --gate` exits 0 with the VM at 693 MB free when the first container begins, and the dangling volume count is unchanged.
