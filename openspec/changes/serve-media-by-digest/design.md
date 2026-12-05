## Context

See proposal.md, Why. What exists today:

- `Lagrange.Storage.Objects` derives every key (`assets/FR-001`) and has `put_stream/4` (multipart), `head/2` and `stream_to/3` (ranges, into any collectable). `template_key/3` shows a key that is not a tenant asset.
- The objects backup (`roles/backups`, `<product>-backup-objects-sync`) syncs the whole bucket a product's `LAGRANGE_OBJECTS_BUCKET` names.
- `Lagrange.Platform.Release.setup/0` runs each extension's `setup_steps/0`. A product puts its own steps in order.
- `Gatehouse.Steps.step/1` holds the built-in steps a product's `gates:` names, and products keep baselines under `ops/baselines/*.tsv` with the `bookkeeping` merge driver.
- `Plug.Static` answers single ranges with `206`.

Measured 2026-12-04 on Axonn production: the 3100 distinct files under `priv/design/templates/*/assets/` are all stored there as house-tenant assets (6363 rows, 5947 distinct checksums, sha256). Those rows are private (`assets/FR-009`), so they are not served by digest. The import source (D3) copies them into `site-media/` on the first deploy instead.

## Evidence

Measured 2026-12-04:

- `axonn-elixir`: `git count-objects -vH` gives a 277 MB pack. The commit that ported the templates (407f03eea) added 127 MB under `apps/axonn/priv/design/templates/*/assets/`, and its push wrote 11245 objects, 156.43 MiB. The landing films under `apps/axonn_web/priv/static/landing-assets/media/` add about 20 MB.
- `reelsberry`: a 270 MB pack, with the landing pictures held twice (`docs/proto` and `apps/reelsberry_web/priv/static/images`).
- Axonn production (`axonn_prod`, read-only `psql`): 121 templates, 97 of them with assets; 6363 `template_assets` rows, all `stored`, 5947 distinct sha256 checksums, 350 MB. All 3100 distinct asset files in git are among them.

## Goals / Non-Goals

**Goals:**

- One mechanism every product adopts with a setup step, a plug and a gate entry.
- No credentials needed to migrate a product's existing media.
- A missing file costs one picture, never a deploy.

**Non-Goals:** the proposal's list.

## Decisions

### D1. Key space `site-media/<sha256>`, derived in `Objects`

`Objects.site_media_key(sha256)` returns `site-media/<hex>` and refuses anything that is not 64 lowercase hex characters (`{:unsafe_object_segment, :digest}`).

- The key holds no tenant id, because site media belongs to the product, not to a tenant.
- It cannot collide with tenant keys, which start with a UUID.
- The ceiling for this kind is `:site_media` with 512 MB, well above films.

Alternative rejected: house-tenant assets keyed by checksum. They need DB rows on every host, so `rclone` alone could not copy them. And serving them publicly would carve an exception into `assets/FR-009`.

### D2. Manifest `media.lock`

The manifest is TSV `path<TAB>sha256<TAB>bytes`, sorted by path, with each path relative to the manifest's directory. A product configures its manifests:

```
config :lagrange_storage, Lagrange.Storage.SiteMedia,
  manifests: [{:axonn, "priv/design/templates"}, {:axonn_web, "priv/static/landing-assets"}]
```

Each entry is `{otp_app, dir}`, resolved with `Application.app_dir/2`, so it works from both a release and a checkout. The manifest gets `merge=bookkeeping` in the product's `.gitattributes`.

### D3. Fetch

`SiteMedia.fetch(opts)` returns `%{cached: n, fetched: n, imported: n, missing: [{path, sha}]}`.

- **Cache.** `<LAGRANGE_STORAGE_ROOT>/site-media/blobs/<sha256>.<ext>` on hosts, `tmp/site-media` in a checkout, `:cache` in tests.
- **Sources per missing blob, in order:**
  1. the build's own file at the manifest path, if present (import);
  2. the host's store (`stream_to/3` into a temp file);
  3. `LAGRANGE_SITE_MEDIA_MIRROR` (a base URL, unset by default, so no host fetches from another unless told to), through `Req` streaming into a temp file.
- **Integrity.** sha256 is computed while writing. A match is renamed into place, a mismatch is deleted and logged.
- **Store writes.** A blob taken from source 1 or 3 is also put to the host's store with `put_stream/4`, unless `head/2` finds it already there. So after one fetch, the host's store is complete, and the backup has it.
- **Failure.** Never `{:error, _}` for missing media. Only an unwritable cache is an error, and the product step decides whether to fall back.

`SiteMedia.materialize(dir_entry, into)` builds a tree for consumers that read files from disk: text files copied from the build, blobs hard-linked at their manifest paths, missing blobs left absent. Axonn's seed uses it.

`SiteMedia.setup_step/0` returns `{"site_media", fun}` for a product's `setup_steps/0`. `mix lagrange.site_media.fetch` is the checkout form that `mix setup` aliases. With no network it warns and exits 0.

### D4. Serving: `LagrangeWeb.Plugs.SiteMedia`

The plug matches only `/site-media/<64 hex>.<ext>` and passes everything else through. It calls `Plug.Static` with options built at runtime: `from` is the blobs directory, and `headers` carry `cache-control: public, max-age=31536000, immutable`. The content type comes from the extension. A blob the cache lacks is a 404. The product mounts it in its endpoint before the router.

Serving from the local cache rather than proxying the store per request: films stream from local disk, and the cache exists anyway for `materialize/2`.

### D5. Publish

`mix lagrange.site_media.publish DIR [--manifest PATH]`:

1. hashes every file under the manifest's covered paths (a `--include` glob, `**/*` by default, excluding the manifest);
2. calls `head/2` per digest and `put_stream/4` for the missing;
3. writes the manifest only after every upload succeeded (S6).

It targets whichever store the environment's `LAGRANGE_OBJECTS_*` names. Migrating needs no publish at all: the release that still carries the files imports them (D3, source 1).

### D6. Gate step `:large_files`

The step compares sizes in the staged diff: `git diff --cached --numstat --diff-filter=AM` for binary detection (`-\t-`), and `git cat-file -s :<path>` for size. Limits:

- binary above 512 KiB → refused;
- any file above 2 MiB → refused.

The allowlist is `ops/baselines/large_files.tsv` (path, reason), with the path configurable by `large_files: [baseline: …]`. The fix line names the publish task and the allowlist.

### D7. Host-to-host copy

Two ways, both idempotent:

- set `LAGRANGE_SITE_MEDIA_MIRROR` to the old host's origin for the new host's first deploy;
- `rclone copy old:<bucket>/site-media new:<bucket>/site-media --checksum`.

`packages/lagrange_storage/README.md` names both.

### Reuse record (Principle XI)

| Candidate | Adopted? | Why |
|---|---|---|
| `Lagrange.Storage.Objects` `put_stream/4`, `head/2`, `stream_to/3`, key derivation | yes | Streaming, multipart, one place for keys |
| `Plug.Static` | yes | Ranges and ETags already |
| `Req` | yes | Already a dependency, streams into a file |
| `:crypto.hash_init/update/final` | yes | sha256 while streaming |
| `Lagrange.Platform.Release` extension `setup_steps/0` | yes | The product orders the step itself |
| `Gatehouse.Steps.step/1` and the `bookkeeping` merge driver | yes | Same shape as the other built-in steps and baselines |
| `rclone` in `roles/backups` | yes, docs only | Host copy without the app |
| `Lagrange.Assets` house assets | no | Private by `assets/FR-009`, and DB rows make a store-only copy impossible |
| `LagrangeWeb.AssetController.send_asset/2` | no | Built around an asset row and its authorisation |
| Garage website buckets | no | Per bucket, so it would expose tenant objects |
| Git LFS, git-annex | no | No LFS server on the 217 bare repositories, and a new tool on every host and lane |

## Risks / Trade-offs

- **The import doubles the bytes on a host that already holds them as house assets** (about 150 MB on Axonn production) → accepted. The two are kept apart because one is private and one is public.
- **A mirror that is set but down** → the store-first order means only the first deploy of an empty host needs it, and `rclone` covers that case.
- **A product forgets to publish before removing its files** → the manifest is written by publish or by the import run while the files are still in the build, and the missing count in the setup report names every gap.
- **The guard stops an agent** → the fix line names both ways out.

## Migration Plan

Products adopt it on their own pin bump:

1. Add the step, the plug and the gate.
2. Generate the manifests with the files still in git, and deploy. The import fills the store.
3. Remove the files from git and deploy again.

Rollback is reverting step 3: the files return to the build, and the import source takes them again.
