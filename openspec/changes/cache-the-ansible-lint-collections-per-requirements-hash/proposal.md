---
status: draft
---

## Why

Owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's 11 proposals to bring precommit on loop host 217 to 5 to 10 minutes by performance
work, not by limiting loops. This is the one about the `ansible_lint` step downloading collections.

The step is `ops/scripts/ansible-lint.sh:17`; the measured facts are under `## Evidence`.

## Evidence

- Axonn's precommit on loop host 217, 2026-12-07, printed `[ansible_lint] Downloading .../community-general-10.7.0.tar.gz`
  and installed it into `/home/loop/lane-gate/axonn/ops/ansible/.collections`; the step took about 234 s.
- The step is `ansible_lint` (`ops/lib/gates.ex:743`, command `ops/scripts/ansible-lint.sh`, reads of
  `packages/*/priv/ansible/**`). Lagrange's script keeps `.collections` inside the tree, stamped with the hash of
  `requirements.yml` (`ops/scripts/ansible-lint.sh:17-21`); Axonn's script installs only when
  `.collections/ansible_collections` is missing (`ops/scripts/ansible-lint.sh:15`, Axonn repo). Both live in the
  checkout, which a gate tree, a shadow tree or a cleaned seat clone does not carry, so each such run downloads from
  galaxy.ansible.com again, and a galaxy outage fails the lint.
- `.collections` is a per-tree cache of a thing that depends on `requirements.yml` alone.

### Open changes matched

- `install-the-starters-collections-from-a-cache-and-run-what-a-green-rerun-skipped` (approved, `testing/FR-1599`):
  the same cache for the starter's converge in `LagrangeHost.Tools`. Cited, not edited. This change covers the other
  consumer, the lint scripts, with the same key (`~/.cache/lagrange/collections/<sha256 of requirements.yml>`), so
  both steps share one tree per hash.
- `lint-the-generated-host-files-in-the-platform-gate`, `run-the-read-only-gate-steps-side-by-side`,
  `converge-a-loop-host-in-one-command`: mention `ansible_lint`; none caches its install. Cited, not edited.
- No draft matched `collections` or `galaxy`.

## What Changes

- **`testing/FR-2049`: the lint scripts install collections once per requirements hash into a host cache and link it.**
  `ops/scripts/ansible-lint.sh` computes the hash of `requirements.yml`, installs into
  `~/.cache/lagrange/collections/<hash>` through a fresh directory renamed into place when the cache lacks it, and
  points the tree's `.collections` at it by a symlink; with the hash cached it makes no request to galaxy.ansible.com.
  The product's own script (Axonn's) takes the same code from one shared function the platform ships beside
  `pins.sh`, so the key and the rename scheme are written once.

## Non-Goals

- Retrying Galaxy downloads; with the cache a download happens only when `requirements.yml` changes.
- The starter's converge cache (`testing/FR-1599`).

## Capabilities

### Modified Capabilities

- `testing`: `testing/FR-2049` (added).

## Consumers

- Axonn: `ops/scripts/ansible-lint.sh` sources the shared function after the pin bump.
  Cost: one first download per host per hash, then none. Escape hatch: removing the cache directory downloads again.

## Impact

- `ops/scripts/ansible-lint.sh`, `packages/lagrange_host/priv/bin/` (the shared function), `ops/test/ansible_lint_script_test.exs`.
