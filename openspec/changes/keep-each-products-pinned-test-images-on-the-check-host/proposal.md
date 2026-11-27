## Why

On 2026-11-27 at 00:48Z the RESHER train `rstrain29` went red on the storage suite: `resher-s3-test` was absent, and `docker create` of `cgr.dev/chainguard/minio@sha256:3b6e40c30ecd...` failed, because the image was present only as `resher/minio-test`. It was restored by a hand `docker tag` at 00:51Z (platform ask A4 of lane asks-1127; evidence from the train log and the orchestrator's note, on the check host, outside this repository).

The docker reclaim of `openspec/changes/reclaim-regenerable-docker-images-before-the-floor-refuses/specs/testing/spec.md:3` (`testing/FR-1502`, approved) removes only images whose tag is a full git object id; a product's test image with another tag is outside its rule today, but nothing keeps such an image present, under the reference the product uses, when something else prunes or retags it.

## What Changes

- **The host role keeps pinned test images (`deployment/FR-1576`).** A `lagrange_host` role takes a list per product of `reference` (the name a product's tests use, such as `cgr.dev/chainguard/minio@sha256:...`) and `digest`. After the role runs, each digest is present on the host and answers to its reference; an image present under another name is tagged with the reference, and one that is absent is pulled.
- **The reclaim spares them.** `testing/FR-1502`'s qualifying test never selects an image whose digest or reference is on the host's pin list, whatever its tag.

## Non-Goals

- Which images a product pins: the product's declaration.
- The reclaim's other rules: `testing/FR-1502`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1576` (added); it extends `testing/FR-1502`.

## Metric

- Product trains red on a test image absent on the check host: 1 on 2026-11-27 (`rstrain29`). Target 0.

## Impact

- `lagrange_host`: a pin step in the role and a pin file the reclaim reads (`packages/lagrange_host`, role files). The reclaim lives in the seat's heavy-run code named by `testing/FR-1502`.
