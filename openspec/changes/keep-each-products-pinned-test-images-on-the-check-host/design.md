## Context

A product's tests name a test image by reference. On the check host the image can arrive under a local tag only (`resher/minio-test`); `docker create` by the digest reference then misses. A reclaim or a prune can remove an image nobody pinned.

## Decisions

- **D1. Pin by digest, answer by reference.** The digest says which bytes; the reference is what the test code asks for. The role makes both true.
- **D2. A pin list file the reclaim reads.** One file on the host under the role's state directory, so the reclaim needs no knowledge of products.
- **D3. Tag, then pull.** A digest present under another name is tagged (free); only an absent digest is pulled.

## Evidence

- RESHER `rstrain29`, 2026-11-27 00:48Z: red on the storage suite, `resher-s3-test` absent, `docker create` of `cgr.dev/chainguard/minio@sha256:3b6e40c30ecd...` failed, image present only as `resher/minio-test`; restored by `docker tag` at 00:51Z. Logs are on the check host, outside this repository.
- `openspec/changes/reclaim-regenerable-docker-images-before-the-floor-refuses/specs/testing/spec.md:3` defines which images the reclaim removes.

## Risks / Trade-offs

- [A pull on a host with no registry access] -> the role reports the absent digest and fails the pin step, not the whole run.
