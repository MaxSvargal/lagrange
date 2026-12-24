## 1. Decision (a person)

- [ ] 1.1 Pick D1, D2 or D3 of design.md; with D1 or D3, read `## Evidence` item 1 first. Record the pick in design.md and drop the options not taken. {no-behavior: a person's decision} {tier: standard}

## 2. The encrypted volume (D2; target: no object byte readable from the host disk without the escrowed key)

- [x] 2.1 Test first: `deployment/FR-1577/S1` to `S3` in `packages/lagrange_host/test/objects_volume_test.exs` (`:local_play` renders of the `objects` role with a loop-device volume; S1 puts an object and searches the backing file for its bytes, S2 converges onto a plain directory, S3 converges after removing the key file and writing it back from a test escrow). Then add the volume, crypttab entry, mount unit, `RequiresMountsFor=` and the read-back to `packages/lagrange_host/priv/ansible/roles/objects/`, and `OBJECTS_VOLUME_KEY` to the irreplaceable secrets and `lagrange_restore_required_secrets`. Oracle: on the base S1 finds `lagrange_garage_home` on the root filesystem. Verify: `mix test.tiers` runs `packages/lagrange_host/test/objects_volume_test.exs` green on a loop host.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/objects/tasks/host.yml` -- drop the read-back that the home is on a `crypt` device; S2 converges onto the plain directory.
  Caught-by: `packages/lagrange_host/test/objects_volume_test.exs` (`deployment/FR-1577/S2`).
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/accounts/tasks/secrets.yml` -- leave `OBJECTS_VOLUME_KEY` out of the irreplaceable list; S3 sees a new key and a volume that does not open.
  Caught-by: `packages/lagrange_host/test/objects_volume_test.exs` (`deployment/FR-1577/S3`).
  Verify: `mix test test/objects_volume_test.exs --include local_play` in `packages/lagrange_host` as root with cryptsetup (not run in this lane: operator mode). The volume steps live in `roles/objects/tasks/volume.yml`, which `host.yml` imports before Garage's directories, so the read-back the first fault drops is there. S1 writes the object's bytes into Garage's data directory rather than through a running Garage; S2 models a manual unlock whose volume nobody opened. `LagrangeHost.LocalPlay` refuses a converged loop host, so the run needs a privileged root container or an unconverged host.
- [x] 2.2 A migration note in `packages/lagrange_host/usage-rules/hosts.md` for hosts converged before this change: stop Garage, copy into the volume, start. {no-behavior: docs}
  Verify: `packages/lagrange_host/usage-rules/hosts.md`, "Moving Garage's home onto its encrypted volume", read against `roles/objects/tasks/volume.yml`.

- [x] 2.3 Test first: `deployment/FR-1577/S4` in `packages/lagrange_host/test/objects_volume_test.exs` converges `host.yml`'s home check, notice and volume import onto a plain home holding an object. Then `roles/objects/tasks/host.yml` imports `volume.yml` only when the home is a mount, empty, or its backing is already LUKS, and prints a notice otherwise. Oracle: on the base the volume steps run over the home and the object is hidden under the mount.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/objects/tasks/host.yml` -- drop the `when:` on the `volume.yml` import; S4 finds a backing file and the object hidden.
  Caught-by: `packages/lagrange_host/test/objects_volume_test.exs` (`deployment/FR-1577/S4`).
  Verify: `mix test test/objects_volume_test.exs --include local_play` in `packages/lagrange_host` as root with cryptsetup (not run here: macOS). Prod 130.17.18.224 converged with it, its 30G home kept plain.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate encrypt-object-store-data-at-rest --strict` and 178 `precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
