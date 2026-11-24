# SCR-002: task 5.1 does not say what of Axonn's export is product-specific beyond the repo

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept: task 5.1 keeps the leak scan, reads `LAGRANGE_REHEARSAL_RECIPIENT` and `/etc/<product>` paths, and takes a product's rewrites through `rehearsal_rewrites/0`; behaviour NO.

Covers: openspec/changes/let-extensions-contribute-routes-and-setup/tasks.md#5.1

## Trigger

Signature: contradiction
Criterion: `platform/FR-229`
Iterations affected: 0 (planning audit, 2026-11-12)
Cost to date on this criterion: $0.00

## Current text

`tasks.md`:

> - [ ] 5.1 Move the rehearsal export into the kernel and declare hosting's `reencrypt_credentials` rewrite. Verify `platform/FR-229/S1`. Oracle: without the rewrite, the export decrypts under the production key.

`design.md:18`: "Axonn's `rehearsal_export.ex` is generic apart from `:axonn` and `Axonn.Repo` ..."

## Why the loop cannot satisfy it

Axonn's export at `0b9ecfdd9` names four product values, not two: `ash_domains(:axonn)`, `Axonn.Repo`, `/etc/axonn/secrets` and `/etc/axonn/axonn.env`. It reads the recipient from `AXONN_REHEARSAL_RECIPIENT`, while the package's `product-rehearsal-export.j2:53` exports `LAGRANGE_REHEARSAL_RECIPIENT`. It also scans the export for production secrets before it leaves the host. A move that carries only the repo and app as config either keeps `/etc/axonn` in the kernel or drops the paths and with them the leak scan, and the env name mismatch survives.

Today on Axonn hosts: `lagrange_backup_rehearsal_module` defaults to `Lagrange.Platform.Release`, which has no `rehearsal_export` until this task, and Axonn's inventory sets neither that variable nor `lagrange_rehearsal_recipient`. A rehearsal export there fails until this task lands or Axonn sets the variable.

## Fault layer

Task

`platform/FR-229` already requires an export with no product module; the task omits parts of the export the requirement covers.

## Proposed replacement

Task 5.1:

> - [ ] 5.1 Move the rehearsal export into the kernel, with the app, repo and Ash domains from configuration, the secrets and env file paths from `/etc/<product>`, the recipient from `LAGRANGE_REHEARSAL_RECIPIENT`, and Axonn's scan for production secrets in the export kept. Declare hosting's `reencrypt_credentials` rewrite; a product's own rewrites use the same `rehearsal_rewrites/0`. Verify `platform/FR-229/S1`. Oracle: without the rewrite, the export decrypts under the production key; an export holding a value from the env file fails the scan.

## Behavior change?

**NO**

For Axonn the export does what its own does today, read from the names the host role already renders. For a product with none, `FR-229` already requires the export. The leak scan is Axonn's current behaviour, kept.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/
- [x] tasks.md: 5.1
- [x] design.md: line 18 and D9
- [ ] tests

## Alternatives considered

- Drop the leak scan as product hardening. Rejected: a rehearsal copy leaves the production host, and the scan is what stops a production secret from going with it.
- Keep `AXONN_REHEARSAL_RECIPIENT` as a fallback. Rejected: the template exports only the framework name; a fallback is a second name nobody sets.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; task 5.1 is ticked and commit ea99e5a7c4 (2026-11-21) put Lagrange.Platform.Release.RehearsalExport on main with the leak scan, the /etc/<product> secrets and env file paths, the app's Ash domains from configuration, LAGRANGE_REHEARSAL_RECIPIENT and the extensions' rehearsal_rewrites/0, which is the replacement this request asked for.
Superseded-by: commit ea99e5a7c4 (Move the rehearsal export into the kernel)
