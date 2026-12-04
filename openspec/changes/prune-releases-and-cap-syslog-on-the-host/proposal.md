## Why

On 2026-11-28 the production host held release directories that
nothing pointed at, and `/var/log/syslog` grew 1.5 GB in 5 days because
rsyslog writes a second copy of the journal.

- `packages/lagrange_host/priv/bin/release.sh:63` keeps five unreferenced
  deployed releases and `:64` five unreferenced staged ones beside the
  three the links name (`current`, `previous`, `previous-2`), and the
  staged copy of a sha stays after its deploy sealed it.
- `packages/lagrange_host/priv/ansible/roles/base/tasks/journal.yml:1`
  caps the journal (`journald-10-product.conf`) and nothing caps the
  files rsyslog writes.

The operator ordered both fixed on 2026-11-28 (said in Russian; translated): "Fix all the bugs you find, automatically" and "Yes, apply."

## What Changes

- `release.sh` keeps no unreferenced release by default: each deploy
  removes the deployed and staged directories that `current`, `previous`,
  `previous-2` and the slot links do not name. `LAGRANGE_KEEP_RELEASES` and
  `LAGRANGE_KEEP_STAGED` still raise the count.
- The base role replaces `/etc/logrotate.d/rsyslog` with a file that
  rotates each rsyslog file daily when it passes 100M, keeps four
  compressed rotations and ignores a missing file.

## Non-Goals

- Stopping rsyslog from writing the duplicate: the journal stays the
  record, the files only get a size bound.
- The loop host's `lagrange-serve`, which already keeps three releases.

## Impact

- `packages/lagrange_host`: `priv/bin/release.sh`, the base role, their
  tests and CHANGELOG.
- A host applies the log cap on the next converge and the release rule on
  the next deploy.
