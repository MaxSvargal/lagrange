## Why

`platform/tasks/caddy.yml` writes `caddy.env` and only then runs `caddy validate` with it. When the new environment is wrong, the converge fails after the bad file is on disk, and the next Caddy restart, a reboot or a later converge's reload, reads it. The Caddyfile is the same: the read-back fails, the file stays.

## What Changes

- **The edge environment is validated before it replaces the old one.** The template task validates its candidate with `caddy validate` against the Caddyfile in place, and leaves the old file when that fails.
- **The Caddyfile is validated the same way** against the environment in place.
- The read-back after both stays, since together they may still disagree; the failure message then names both files.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: a converge never leaves an edge environment or Caddyfile that Caddy refuses.

## Impact

- `lagrange_host`: `roles/platform/tasks/caddy.yml` and `caddy_sites.yml` (a `validate:` on each template), a test reading them.

## Non-Goals

- Validating a product's site file alone, which Caddy cannot adapt without the Caddyfile importing it.

## Consumers

- Every product's edge; nothing changes for a valid configuration.
