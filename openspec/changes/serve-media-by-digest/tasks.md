## 0. Owner answers

- 2026-12-04 (Axonn session, translated): "Why are the templates in git and not in the object store?"; "Yes" (approve and run the change); "Why not right away? This is generic functionality, isn't it?" (build it in Lagrange now, not in Axonn first).
- Decided 2026-12-04: approved by the operator's request to run the Axonn change it is built for.

## 1. Storage

- [ ] 1.1 `Objects.site_media_key/1` and the `:site_media` ceiling (design D1). Oracle: a property over random binaries in `packages/lagrange_storage/test/lagrange/storage/objects_test.exs`. Only 64 lowercase hex characters yield `site-media/<hex>`; everything else is `{:error, {:unsafe_object_segment, :digest}}`. Fault-inject: accept uppercase hex, which the property must catch. {tokens: 10000}
- [ ] 1.2 `Lagrange.Storage.SiteMedia`: manifest read and write, `fetch/1` with the three sources and store write-back, `materialize/2`, `setup_step/0` (design D2, D3). Oracle: `assets/FR-026/S1` (a counting store and a `Req.Test` mirror see no request on the second run), `S2` (an empty build and store, with a mirror, ends with the blob in the cache and `head/2` finding it in the store), `S3` (files in the build reach the store, and the mirror stub sees no request) and `S4` (wrong bytes from the mirror leave neither cache nor store holding them, and the log names path and digest), in `packages/lagrange_storage/test/lagrange/storage/site_media_test.exs` against the test bucket. Fault-inject: skip the store write-back after a mirror fetch, which S2 must catch. {tokens: 60000} {tier: standard}
- [ ] 1.3 `mix lagrange.site_media.fetch` and `mix lagrange.site_media.publish` (design D5). Oracle: `assets/FR-026/S6` in `packages/lagrange_storage/test/lagrange/storage/site_media_publish_test.exs` (a store stub failing the second upload leaves `media.lock` byte-identical), plus a second publish that uploads nothing. Fault-inject: write the manifest before the uploads, which S6 must catch. {tokens: 30000} {tier: standard}

## 2. Web

- [ ] 2.1 `LagrangeWeb.Plugs.SiteMedia` (design D4). Oracle: `assets/FR-026/S5` in `packages/lagrange_web_kit/test/lagrange_web/plugs/site_media_test.exs` (`Range: bytes=0-99` on a cached blob gives `206`, 100 bytes and the immutable header). Also: `/site-media/../x` and a non-hex name pass through untouched, and a missing blob is a 404. Fault-inject: drop the `headers` option, which S5 must catch. {tokens: 20000} {tier: standard}

## 3. Gate

- [ ] 3.1 `Gatehouse.Steps.step(:large_files)` with its allowlist (design D6), listed in the module doc's built-in steps. Oracle: `gates/FR-1582/S1`, `S2` and `S3` in `packages/gatehouse/test/gatehouse/steps_large_files_test.exs`, each run over a temp git repository with staged files. Fault-inject: apply the 2 MiB limit to binaries too, which S1 must catch. {tokens: 30000} {tier: standard}

## 4. Docs

- [ ] 4.1 `packages/lagrange_storage/README.md` names the setup step, the plug, the gate entry, the `rclone copy … site-media … --checksum` line and the `LAGRANGE_SITE_MEDIA_MIRROR` bootstrap (design D7). Verify: `mix docs.rules` passes. {tokens: 5000} {tier: standard}
