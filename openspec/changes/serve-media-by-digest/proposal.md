## Why

Products carry their site media as git blobs. Axonn's ported templates (`apps/axonn/priv/design/templates/*/assets/`, 127 MB packed) and landing films (`apps/axonn_web/priv/static/landing-assets/media/`) are half of its 277 MB history, and one template port pushed 156 MiB. Reelsberry's history is 270 MB, with its landing pictures kept twice, under `docs/proto` and `apps/reelsberry_web/priv/static/images`. The bytes are only read at deploy time, and nothing stops the next port from adding more. The mechanism is the same for every product, so it belongs to the platform (measurements in design.md, `## Evidence`).

Axonn's owner, 2026-12-04, translated: "Why are the templates in git and not in the object store? There are ways to move data from one Garage to another on a different host." Asked why the mechanism would wait in Axonn: "Why not right away? This is generic functionality, isn't it?"

## What Changes

- **Site media by digest** (`assets/FR-026`).
  - A product names a media directory with a `media.lock` manifest (path, sha256, bytes) and carries no bytes in git.
  - The platform stores each file once at a derived key `site-media/<sha256>` in the product's bucket. The existing objects backup already covers that bucket.
  - At deploy and at setup, the platform fetches each file the host's cache lacks, trying sources in order:
    1. the file the build still carries (this is how the first deploy after a migration imports its files with no credentials);
    2. the host's own store;
    3. another host's public media address.
  - Every file is checked against its sha256. Whatever came from outside the host's own store is stored into it, so each host ends up holding the full set.
  - The host serves cached files at `/site-media/<sha256>.<ext>`, publicly, with ranges and an immutable cache lifetime.
  - A file no source holds is logged, and the deploy goes on.
  - `mix lagrange.site_media.publish DIR` uploads a directory's files to a store and writes the manifest last.
- **Large-file guard** (`gates/FR-1582`). A built-in `:large_files` gate step refuses a staged binary over 512 KiB, or any file over 2 MiB, unless the file's path is in the product's allowlist.
- **Copy between hosts.** Because the keys are content addresses, one host's fetch through another's public address, or `rclone copy src:<bucket>/site-media dst:<bucket>/site-media`, is a one-way copy that is safe to repeat. The host backup how-to gains the line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `assets`: adds `assets/FR-026`, site media named by digest, fetched at deploy, served publicly and copied between hosts.
- `gates`: adds `gates/FR-1582`, the built-in large-file step.

## Impact

- `lagrange_storage`: `Lagrange.Storage.Objects.site_media_key/1`, a `Lagrange.Storage.SiteMedia` module (manifest, fetch, publish, cache), and the `lagrange.site_media.fetch` and `lagrange.site_media.publish` mix tasks.
- `lagrange_web_kit`: a `LagrangeWeb.Plugs.SiteMedia` plug that a product endpoint mounts.
- `gatehouse`: `Gatehouse.Steps.step(:large_files)` and its baseline file.
- `docs`: the host backup how-to.
- Products adopt it with one setup step, one endpoint line, one gate entry and their manifests. Axonn's `move-site-media-to-object-storage` is the first.

## Consumers

- Axonn: `apps/axonn/lib/axonn/design/templates/seed.ex` seeds 108 templates from `priv/design/templates` with their `assets/` folders (127 MB), and `ops/scripts/package-marketing-landing.sh` ships the landing films (25 MB). With this change, the seed reads a tree that the fetch materializes, and the landing names `/site-media/` addresses.
  Cost: one setup step before `seed_templates`, one plug in `AxonnWeb.Endpoint`, `:large_files` in its gates, and two `media.lock` files.
  Escape hatch: a directory with no `media.lock` is read from `priv` exactly as today.
- Reelsberry: `apps/reelsberry_web/priv/static/images` and `apps/reelsberry/priv/fonts` hold landing pictures and fonts of 500–750 KB each, with the pictures copied again in `docs/proto`. It needs the guard and the same fetch and serve.
  Cost: the same three lines and a manifest.
  Escape hatch: leave `:large_files` out of its gates and keep its files in git.

## Non-Goals

- A new bucket, Garage website access, Garage cluster replication, or an Ansible role change.
- Serving house-tenant assets by digest. `assets/FR-009` keeps them private. Site media is a separate key space that holds only what a product ships publicly.
- Git LFS or git-annex.
- Rewriting any product's git history. That stays an attended step of each product's own change.
- Moving test fixtures out of git. The guard's allowlist keeps them.
