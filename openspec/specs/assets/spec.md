# assets Specification

## Purpose
What a project holds that is not code — files a person put there and files the
platform produced — how they are identified, who may read them, what the
platform will accept, and how the bytes reach a reader. The structure lives in
`Axonn.Assets` and is derived by `mix openspec.ash.sync`; this prose carries
only what the DSL cannot say.

## Requirements

### Requirement: `assets/FR-001` — an object key is derived, never supplied

The location of an asset's bytes MUST be derived from the tenant that owns them
and the asset's own identity. A caller MUST NOT be able to supply, influence or
observe-then-reuse a key, and a derived key MUST NOT be able to name a location
outside its tenant's prefix.

Derivation MUST refuse rather than sanitise. A component that cannot be made
into a safe path segment is an error, and the error MUST name the **field**
that was unsafe and never the value — the discipline
`Axonn.Storage.Filesystem` already states for `{:error, {:unsafe_storage_segment,
:tenant_ref}}`, for the same reason: the value is attacker-controlled and the
error is read by an operator.

⚠️ This is the whole of tenant isolation for bytes. The rows are policy-isolated
(`Axonn.Hosting.Project`'s trade), and the objects are prefix-isolated. There is
no third mechanism underneath these two.

#### Scenario: a key is confined to its tenant {#assets/FR-001/S1}
- **WHEN** an asset's storage location is derived
- **THEN** it falls under that tenant's prefix, and no input to the derivation
  can produce a location under another tenant's prefix or above the bucket root

#### Scenario: an unsafe component is refused, not repaired {#assets/FR-001/S2}
- **WHEN** a component of the derivation cannot be a safe path segment
- **THEN** derivation returns an error naming the field, no key is produced, and
  the offending value does not appear in the error

### Requirement: `assets/FR-002` — what may be stored is decided from the bytes

Whether the platform accepts a file MUST be decided by inspecting the bytes.
The filename, its extension, and any content type the client declared MUST NOT
reach that decision. A file whose bytes are not one of the accepted kinds MUST
be refused by name, and nothing MUST be written — neither a row nor an object.

SVG MUST be refused whatever its bytes and whatever it is called. An SVG is a
script-bearing document; the change records the reasoning, and the refusal is a
named outcome a person sees rather than a silent drop.

⚠️ **Stated limitation: metadata is retained.** An accepted image keeps whatever
it arrived with, EXIF and GPS included, and anyone permitted to read the asset
can read that. Stripping it needs an image library this change deliberately does
not adopt. This sentence exists so the limitation is a recorded decision rather
than something found later.

#### Scenario: the name does not decide {#assets/FR-002/S1}
- **WHEN** a file whose bytes are an accepted image arrives under a name and
  declared content type that say otherwise
- **THEN** it is accepted, and what is recorded as its media type is what the
  bytes are

#### Scenario: a disguised file is refused {#assets/FR-002/S2}
- **WHEN** a file whose bytes are not an accepted kind arrives under a name that
  claims it is
- **THEN** it is refused by name, and no row and no object exist afterwards

#### Scenario: SVG is refused {#assets/FR-002/S3}
- **WHEN** an SVG document is offered
- **THEN** it is refused as a named outcome, distinguishable by the caller from
  a storage failure

### Requirement: `assets/FR-003` — provenance is the platform's word, not the caller's

How an asset came to exist MUST be decided by the action that creates it and
MUST NOT be accepted from a caller in any form — not as an attribute, not as an
argument, not as a default a request can override.

The reason is that provenance is read as a fact about the platform: "a person
put this here" and "the platform generated this" are the two claims a builder,
an operator and a later audit rely on, and a request that can state either can
state the wrong one. A second creating action is how a later change adds a
second provenance; adding an argument to an existing one is not.

#### Scenario: a caller cannot state provenance {#assets/FR-003/S1}
- **WHEN** a request supplies a provenance value by any route the create action
  exposes
- **THEN** it is ignored or refused, and the stored value is the one the action
  itself sets

### Requirement: `assets/FR-004` — an asset is available only when its bytes are

Recording an asset and writing its bytes are two operations that can fail
independently, and the platform MUST NOT present an asset whose bytes did not
land as though they had. A record whose bytes are not known to be written MUST
NOT appear in a project's assets, MUST NOT be served, and MUST remain
identifiable so that its orphaned or missing object can be found later.

⚠️ The failure this forbids is the interesting one: a crash between the two
writes. Both outcomes — a record with no object, an object with no record — MUST
be recoverable by inspection rather than by comparing the two stores by hand.

#### Scenario: a half-written asset is not available {#assets/FR-004/S1}
- **WHEN** the record exists but the bytes were never confirmed written
- **THEN** the asset is absent from the project's assets and a request for its
  bytes is refused

#### Scenario: the incomplete record remains findable {#assets/FR-004/S2}
- **WHEN** a record whose bytes were never confirmed is looked for by an
  operator
- **THEN** it is found and readable as incomplete, rather than being silently
  removed or indistinguishable from a complete one

### Requirement: `assets/FR-005` — every read of bytes is authorised at the moment of the read

Bytes MUST reach a reader only through a path that checks, on that request,
that this reader may read this asset. The platform MUST NOT hand out a
reference to an asset's bytes that continues to work after the reader's
permission to read it would have been withdrawn, except the bounded provider
path below.

There are exactly three byte paths, and they are different mechanisms rather
than three configurations of one:

- **A person reading through the Studio.** The request is resolved against
  the asset's policies and the bytes, or the requested range of them, are
  streamed in the response. The bucket is not reachable by the browser for
  reads.
- **An agent reading during a run.** The assets the run is entitled to are
  written as files into that run's own directory before it starts, over the
  path derivation the platform already owns. The agent receives no
  credential, no URL and no second authorisation path. An agent that cannot
  reach the store cannot be tricked into reaching another tenant's part of
  it.
- **A media provider fetching a step's input.** When an external provider
  can take an input only by URL, the media gateway MAY issue a presigned GET
  for exactly one object the step declared as input. It is issued at the
  moment the step calls the provider, after the run's scope is checked. It
  is valid for at most 15 minutes and is never shown to a person or an
  agent. This is the only reference that outlives its check, and its
  lifetime is its bound.

⚠️ A URL that a *generated application* serves to its own visitors is none
of these. That is the generated app's asset path, it is that application's
decision to publish, and it MUST NOT be how the Studio, an agent or a
provider reads.

The write that puts files into a run's directory MUST happen as part of
preparing a run, before the run's first role can read anything. A run that
starts and then discovers its assets has a window in which the same brief
behaves two different ways depending on timing, which is worse than not
having the files at all.

⚠️ What a run is entitled to is the **project's** stored assets, not the
ones attached to the brief that started it. A file a builder attached three
briefs ago is still a file the project holds. Entitlement is a permission
question and attachment is an authorship one, and keeping them the same
question is how a second, quieter permission model gets built by accident.

#### Scenario: another tenant's asset is refused {#assets/FR-005/S1}
- **WHEN** a reader requests the bytes of an asset belonging to a tenant other
  than the one they are acting for
- **THEN** the request is refused, and the response does not distinguish "exists
  but is not yours" from "does not exist"

#### Scenario: an agent reads files, not the store {#assets/FR-005/S2}
- **WHEN** a run is prepared with assets it is entitled to
- **THEN** those assets are present as files under that run's own directory, and
  the run holds no credential for the object store

#### Scenario: the files are there before the run is {#assets/FR-005/S3}
- **WHEN** a run is started for a project that holds stored assets
- **THEN** those assets are already files in the run's own directory by the time
  the run's first role begins, and a run started for a project holding none
  begins just the same

#### Scenario: a provider URL names one declared input and expires {#assets/FR-005/S4}
- **WHEN** the media gateway calls a provider with a step whose declared inputs are two assets
- **THEN** it issues at most two presigned URLs, one per declared input and none for any other object
- **AND** each URL is refused by the store 15 minutes after it was issued

### Requirement: `assets/FR-006` — removing an asset removes its bytes

Removing an asset MUST remove both the record and the object. Removal MUST NOT
leave the record gone and the object present, because an object whose record is
gone is unreachable by every interface and is invisible to every later count.

If the two cannot both be completed, the record MUST be the one that survives,
so that the remaining work is discoverable.

This requirement removes **one** asset at a time. Removing everything a tenant
holds when its offboarding is finalized is `tenancy/FR-015`, which keeps the
same order: objects first, records after.

#### Scenario: the object goes with the record {#assets/FR-006/S1}
- **WHEN** an asset is removed
- **THEN** its bytes are no longer retrievable and its record is gone

#### Scenario: a failed object removal does not orphan {#assets/FR-006/S2}
- **WHEN** the record can be removed but the object cannot
- **THEN** the record remains and the failure is reported, rather than the
  record being removed and the object left behind

### Requirement: `assets/FR-007` — tags are the person's vocabulary and carry no system meaning

Tags MUST be created, renamed and removed by the people who use them, and the
platform MUST NOT read a tag to decide anything: not what may be stored, not who
may read it, not what an agent is given, not how anything is billed. A tag whose
name collides with a provenance value means nothing.

A tag's scope is the tenant, not the project, so one word can be applied across a
tenant's projects.

Attaching a tag to an asset MUST require that **both** the tag and the asset
belong to the acting tenant. Checking one side is the hole: another tenant's tag
id attached to this tenant's asset publishes that tenant's vocabulary here.

#### Scenario: a cross-tenant attachment is refused {#assets/FR-007/S1}
- **WHEN** an attachment names a tag belonging to one tenant and an asset
  belonging to another
- **THEN** it is refused, whichever of the two the actor owns

#### Scenario: a tag decides nothing {#assets/FR-007/S2}
- **WHEN** an asset carries a tag whose name matches a provenance value
- **THEN** the asset's recorded provenance is unchanged and no decision the
  platform makes about the asset differs from the untagged case

### Requirement: `assets/FR-008` — served bytes cannot become platform code

Bytes a person supplied are served from the platform's own origin, and the
platform MUST NOT let them act as though they were part of it. A response
carrying an asset MUST:

- declare the media type the platform derived from the bytes, and never one
  taken from the request or from the filename;
- instruct the reader not to re-sniff the type;
- be presented as a file rather than as a document to render, unless the derived
  type is one the platform has decided is safe to render inline;
- carry no ambient authority — a response body that a reader's browser executes
  MUST NOT be able to act as the signed-in person.

⚠️ The accepted set and the render-inline set are two decisions, not one. A
format may be safe to store and unsafe to render, and conflating them is how a
store becomes an execution surface.

#### Scenario: the derived type is what is declared {#assets/FR-008/S1}
- **WHEN** an asset is served whose filename claims a different type from its
  bytes
- **THEN** the response declares the derived type, and the reader is instructed
  not to sniff a different one

#### Scenario: an asset is not a page {#assets/FR-008/S2}
- **WHEN** an asset whose derived type is not in the render-inline set is
  requested
- **THEN** it is delivered as a file rather than rendered in place

### Requirement: `assets/FR-009` — an asset a template links is readable by every tenant that can start from the template

An asset the house tenant owns and a published or retired template links SHALL be readable by any signed-in person and any run that can start from that template, through the same two byte paths as every other asset (`assets/FR-005`): the Studio path, authorised at the moment of the read by the link from the template, and the run's own directory, written before the run starts. A link that a deleted template left detached, because designs had been started from it (`design/FR-277`), SHALL authorise the same read, so those designs keep showing their images. An asset a draft template links SHALL be readable through the design frame's origin by the tenant that owns it, so a draft opened in Studio shows its images, and by no other tenant. No other house-tenant asset SHALL be readable outside the house tenant.

A template's document SHALL link its assets by the platform's asset path, never by an object store address. When a design built from a template is materialized, the application SHALL carry its own copies, served as that application's assets.

#### Scenario: another tenant's preview loads a template image {#assets/FR-009/S1}

- **WHEN** a person in tenant A previews a design started from a captured template
- **THEN** the template's images load, and tenant A gains no read of any other house-tenant asset

#### Scenario: an unsaved capture's asset is not readable {#assets/FR-009/S2}

- **WHEN** a person outside the house tenant requests an asset kept by a capture that was never saved
- **THEN** the read is refused

#### Scenario: a draft's images show in its own Studio {#assets/FR-009/S3}

- **WHEN** the house tenant opens a draft template in Studio, and another tenant asks the frame origin for the same asset
- **THEN** the house tenant's frame loads the draft's images, and the other tenant's read is refused

### Requirement: `assets/FR-010` — a re-read of bytes the reader holds is authorised, and transfers none

A response carrying an asset's bytes SHALL carry a validator that identifies
those bytes. A request that presents a matching validator SHALL be authorised
exactly as a first read is (`assets/FR-005`), and when it is admitted SHALL be
answered as unchanged, without the bytes and without reading them from the
store.

A request that presents a matching validator and is not admitted SHALL be
refused as a first read is refused. A validator is never a permission.

#### Scenario: a held asset is not sent again {#assets/FR-010/S1}

- **WHEN** a member has read an asset, and requests it again presenting the
  validator from that response
- **THEN** the response says the asset is unchanged, carries no bytes, and the
  object store is not read

#### Scenario: a validator does not outlive the permission {#assets/FR-010/S2}

- **WHEN** a reader of another organization presents a matching validator for
  an asset that is not theirs
- **THEN** the request is refused as `assets/FR-005/S1` refuses it

### Requirement: `assets/FR-011` — every generated image is kept as the tenant's asset, with what produced it

Every image the platform generates or edits for a tenant SHALL be stored as an
asset of the project it was made for, whatever asked for it: a designer, a
coder, or a person in Studio. An image that was generated and then not used
SHALL still be kept. Nothing generated SHALL exist only in an agent's workspace
or a response.

A generated asset's provenance SHALL be `generated`, set by its own creating
action (`assets/FR-003`). It SHALL record the prompt it was made from and the
image model that made it. When it is an edit of another asset, it SHALL record
that asset. These are the platform's record of the call and SHALL NOT be
accepted from a caller as anything other than the request itself.

What may be stored is still decided from the bytes (`assets/FR-002`). A
provider reply whose bytes are not an accepted image SHALL be refused like any
other file, and the caller told so.

#### Scenario: an agent's unused generation is still in the project {#assets/FR-011/S1}

- **WHEN** a designer generates three images and its design uses one
- **THEN** the project's assets hold all three, each with provenance
  `generated`, its prompt and its model

#### Scenario: an edit names its source {#assets/FR-011/S2}

- **WHEN** an image asset is edited by prompt
- **THEN** a new asset is stored that names the edited asset as its source,
  and the source asset is unchanged

### Requirement: `assets/FR-012` — every completed design document is kept as an asset of its project

When a design variant completes, the platform SHALL store its document as an
asset of the variant's project, with provenance `generated`, naming the variant.
A regeneration produces a new variant and therefore a new asset. Earlier ones
are kept. A person's edits on the canvas (`design/FR-313`) do not create new
assets. The asset holds the document as the designer produced it.

The document's media type SHALL be HTML, set by the action that stores it,
because the platform produced the bytes. It SHALL NOT be accepted from a caller.
HTML SHALL NOT join the kinds a person may upload (`assets/FR-002`). It SHALL
NOT be in the render-inline set (`assets/FR-008`). A design document asset is
delivered as a file when its bytes are requested, and shown as a design only
through the design frame.

Failing to store the asset SHALL NOT fail the variant. The failure SHALL be
logged against the variant, and the next completion pass SHALL retry it.

#### Scenario: a design and its regeneration are both kept {#assets/FR-012/S1}

- **WHEN** a design variant completes, and the builder regenerates it and that
  variant completes
- **THEN** the project holds two HTML assets, each naming its own variant

#### Scenario: a design document is a file, not a page {#assets/FR-012/S2}

- **WHEN** a design document asset's bytes are requested from the platform's
  origin
- **THEN** the response is an attachment that declares HTML, instructs the
  reader not to sniff, and is not rendered

### Requirement: `assets/FR-013` — the design frame reads a project asset only by a path the platform signed for the document it is showing

The design frame's origin SHALL serve a project's asset only on a path that
carries a signature the platform made over that asset and its tenant. The read
SHALL be refused, unless all of the following hold:

- the signature verifies;
- the asset is stored;
- the asset belongs to the tenant the frame's host names.

The platform SHALL make these signatures only when it hands a document to the
frame, and only for the assets that document references by the platform's
asset path, or for an asset a person has just chosen to place on the canvas.
The signature for the document that is shown SHALL be the only means script in
the frame has to address an asset. Knowing an asset's id SHALL NOT be enough to
read it.

Removing an asset SHALL make its signed paths fail. The frame's other routes
keep their rule: nothing on that origin reads a variant, a project or a user.

#### Scenario: a generated image shows on the canvas {#assets/FR-013/S1}

- **WHEN** a design whose document references a project asset by its platform
  path is opened in Studio
- **THEN** the frame loads the image from a signed frame path

#### Scenario: an id alone reads nothing {#assets/FR-013/S2}

- **WHEN** the frame origin is asked for a project asset by id with no
  signature, or with a signature made for another asset
- **THEN** the read is refused

#### Scenario: another tenant's frame cannot use a leaked path {#assets/FR-013/S3}

- **WHEN** a signed path minted for tenant A's asset is requested on a frame
  host that names tenant B
- **THEN** the read is refused

### Requirement: `assets/FR-014` — a rejected design's asset puts it back on the canvas

The asset of a rejected design (`design/FR-426`, `assets/FR-012`) SHALL be marked as rejected in the project's assets and SHALL offer "Restore to canvas". Restoring SHALL clear the design's rejection and put it back on its conversation's canvas with the document it answered with when it was rejected, its revisions included.

A restored design SHALL be choosable while its run still waits on the design-selection choice, and SHALL be on the canvas but not choosable once a design has been chosen, as a design of a settled run is. Restoring launches nothing and costs nothing, so it SHALL NOT be refused by the run's design bound (`design/FR-296`). A design that is not rejected offers no restore. Restoring is refused only to a scope that cannot write the design.

A failed design has no document and no asset. It leaves the canvas with its round and is not restored.

#### Scenario: a rejected design comes back {#assets/FR-014/S1}

- **WHEN** a round of three designs was rejected and the new round is on the canvas, and the person presses "Restore to canvas" on the second rejected design's asset
- **THEN** the second rejected design is on the canvas again, with its document unchanged
- **AND** while the run waits on the choice, it can be chosen

#### Scenario: restoring is not bound {#assets/FR-014/S2}

- **WHEN** the run holds the bound's number of designs that are not rejected and the person restores a rejected one
- **THEN** it is restored
- **AND** no design is launched

### Requirement: `assets/FR-015` — an object of any size streams; none is held whole

Writing or reading an object SHALL stream it in bounded chunks, whatever
its size. The memory a transfer uses SHALL NOT grow with the object. Each
kind of object (asset, artifact, transcript, run archive) SHALL have its
own size ceiling, read from configuration. An object over its kind's
ceiling SHALL be refused before any byte is stored, with the ceiling named.

#### Scenario: a large object streams in bounded memory {#assets/FR-015/S1}
- **WHEN** an object several times larger than the chunk size is written and read back
- **THEN** the bytes read equal the bytes written
- **AND** the process's memory during either transfer stays below a bound independent of the object's size

#### Scenario: an object over its kind's ceiling is refused {#assets/FR-015/S2}
- **WHEN** an upload declares a size over its kind's ceiling
- **THEN** it is refused before any part is presigned, and the message names the ceiling

### Requirement: `assets/FR-016` — a browser uploads straight to the store, under a key it cannot choose

A person's upload SHALL go from their browser to the object store, not
through the app. The platform SHALL first reserve the asset and derive its
key (`assets/FR-001`). It SHALL then presign part uploads for that key and
no other, valid for at most 15 minutes. An expired part URL SHALL be
renewable for the same reserved upload, so a slow upload completes.

The asset SHALL become stored only when the upload is confirmed and the
platform has checked three things, all by reading the stored object:
- its size;
- its media type, derived from its leading bytes (`assets/FR-002`);
- its checksum, computed by streaming it.

A part that failed SHALL be retried alone. A type the platform does not
accept SHALL be refused at confirmation, the object deleted, and the reason
shown to the person.

#### Scenario: an upload lands only at its reserved key {#assets/FR-016/S1}
- **WHEN** a presigned part URL is used to write any key other than the reserved one
- **THEN** the store refuses the write

#### Scenario: an asset is stored only after confirmation {#assets/FR-016/S2}
- **WHEN** every part has been uploaded but the upload is not yet confirmed
- **THEN** the asset is absent from the project's assets
- **AND** after confirmation it is present with the size, media type and checksum read from the stored object

#### Scenario: a dropped part is resent alone {#assets/FR-016/S3}
- **WHEN** one part of a multipart upload fails and is retried
- **THEN** the confirmed object equals the file the person chose, and no other part was sent twice

### Requirement: `assets/FR-017` — an upload never finished is reclaimed

Parts of an upload left incomplete for one day SHALL be removed by the
store's own lifecycle rule. A reserved asset whose upload was never
confirmed SHALL stay findable as incomplete for seven days. After that it
SHALL be discarded with its object. The bucket's lifecycle and CORS rules
SHALL be applied by provisioning, and applying them twice SHALL change
nothing.

#### Scenario: an abandoned upload is removed {#assets/FR-017/S1}
- **WHEN** a reserved upload has had no confirmation for seven days
- **THEN** the sweep discards the asset and its object, and the person's other assets are untouched

### Requirement: `assets/FR-018` — media is read in ranges

The Studio's byte path SHALL answer a range request with that range only,
streamed from the store, so a video starts playing and seeks without
downloading the whole file. A range outside the object SHALL be answered as
unsatisfiable. Each range request SHALL be authorised like any read
(`assets/FR-005`) and served with the headers `assets/FR-008` requires.

#### Scenario: a seek reads only the range {#assets/FR-018/S1}
- **WHEN** a person seeks to the middle of a stored video
- **THEN** the response carries only the requested range, with partial-content status and the object's total size

### Requirement: `assets/FR-022` — any product serves its assets through the framework's byte route

A product SHALL serve an asset's bytes through the framework's byte route
with the same read, headers, validators and ranges the app builder's
assets get (`assets/FR-005`, `FR-008`, `FR-010`). A read beyond the
tenant's own assets SHALL happen only when the product configures one;
without it, an asset outside the tenant SHALL get the same `404` as one
that does not exist.

#### Scenario: a second product serves its own asset and refuses another tenant's {#assets/FR-022/S1}
- **GIVEN** a product with no linked-asset reader, and a stored video asset in tenant A and one in tenant B
- **WHEN** a member of A requests A's asset, then bytes 0–99 of it, then B's asset
- **THEN** the first answer is `200` with the derived type and `nosniff`, the second is `206` with 100 bytes, and the third is the same `404` body as an id that names nothing

### Requirement: `assets/FR-023` — every download keeps its file's name

Every response that hands a person a file SHALL name it with an
RFC 6266 disposition: an ASCII `filename` with quotes, backslashes and
control bytes removed or escaped, and a UTF-8 `filename*` carrying the
name exactly. This SHALL hold for a stored asset, a run's deliverable and
a zip of several. Whether the file is
rendered in place or saved stays the decision `assets/FR-008` makes.

#### Scenario: an asset with a Cyrillic name downloads under it {#assets/FR-023/S1}
- **GIVEN** a stored PDF asset whose file name is `обложка.pdf`
- **WHEN** a member of its tenant downloads it
- **THEN** the response is an attachment whose `filename*` decodes to `обложка.pdf`, and whose `filename` is ASCII

#### Scenario: a name cannot split the header {#assets/FR-023/S2}
- **GIVEN** a stored asset whose file name contains a quote, a backslash and a line break
- **WHEN** it is downloaded
- **THEN** the response carries one `content-disposition` header, and no other header is added by the name

## Declared contract

Generated from the Ash DSL. Never hand-edited — change the resource and run
`mix openspec.ash.sync`.

<!-- ash-derived:start domain=Axonn.Assets -->

_Generated by `mix openspec.ash.sync` from the Ash DSL. Do not edit._

**Domain:** `Axonn.Assets`

### `Axonn.Assets.Asset`

**Multitenancy:** `:attribute`, attribute `:tenant_id`.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `byte_size` | `Integer` | yes | yes | -- |
| `checksum` | `String` | yes | yes | -- |
| `collection` | `String` | yes | yes | -- |
| `declared_size` | `Integer` | yes | yes | -- |
| `derived_from_id` | `UUID` | yes | yes | -- |
| `filename` | `String` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `key` | `String` | no | yes | -- |
| `media_type` | `String` | no | yes | -- |
| `model_ref` | `String` | yes | yes | -- |
| `origin` | `Atom` | no | yes | -- |
| `poster_key` | `String` | yes | yes | -- |
| `project_id` | `UUID` | no | yes | -- |
| `prompt` | `String` | yes | yes | -- |
| `published_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `state` | `Atom` | no | yes | `:reserved` |
| `stored_at` | `UtcDatetimeUsec` | yes | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |
| `updated_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `upload_id` | `String` | yes | yes | -- |
| `variant_id` | `UUID` | yes | yes | -- |
| `withdrawn_at` | `UtcDatetimeUsec` | yes | yes | -- |

#### Identities

- `one_per_variant`: `variant_id`

#### Relationships

- `project` (`belongs_to`) -> `Axonn.Assets.HostProject`

#### Actions

- **`sweep_abandoned`** (`action`) -- **escape hatch:** generic (`Axonn.Assets.Actions.SweepAbandoned`)
  - Discards each `:abandoned` asset with its object; the `:sweep` schedule calls it. 
- **`reserve`** (`create`)
  - Records an asset a person uploaded, before its bytes are written. The row is `:reserved` until `:store` confirms what landed (`assets/FR-004`), and its provenance is set here rather than accepted (`assets/FR-003`). 
  - arg `filename`: `String`, nullable no
  - arg `media_type`: `String`, nullable no
  - change set_attribute(attribute: `:filename`, value: arg(filename))
  - change set_attribute(attribute: `:media_type`, value: arg(media_type))
  - change set_attribute(attribute: `:origin`, value: `:uploaded`)
  - change set_attribute(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.DeriveKey`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`reserve_design`** (`create`)
  - Records a completed design variant's document before its bytes are written (`assets/FR-012`). The platform produced the bytes, so the action sets the media type and the provenance; neither is accepted. 
  - arg `filename`: `String`, nullable no
  - arg `variant_id`: `UUID`, nullable no
  - change set_attribute(attribute: `:variant_id`, value: arg(variant_id))
  - change set_attribute(attribute: `:filename`, value: arg(filename))
  - change set_attribute(attribute: `:media_type`, value: `"text/html"`)
  - change set_attribute(attribute: `:origin`, value: `:generated`)
  - change set_attribute(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.DeriveKey`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`reserve_generated`** (`create`)
  - Records an image the platform generated, before its bytes are written, with the prompt, the model and the asset it was made from (`assets/FR-011`). The provenance is set here rather than accepted (`assets/FR-003`). 
  - arg `derived_from_id`: `UUID`, nullable yes
  - arg `filename`: `String`, nullable no
  - arg `media_type`: `String`, nullable no
  - arg `model_ref`: `String`, nullable no
  - arg `prompt`: `String`, nullable no
  - change set_attribute(attribute: `:filename`, value: arg(filename))
  - change set_attribute(attribute: `:media_type`, value: arg(media_type))
  - change set_attribute(attribute: `:prompt`, value: arg(prompt))
  - change set_attribute(attribute: `:model_ref`, value: arg(model_ref))
  - change set_attribute(attribute: `:derived_from_id`, value: arg(derived_from_id))
  - change set_attribute(attribute: `:origin`, value: `:generated`)
  - change set_attribute(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.DeriveKey`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`reserve_referenced`** (`create`)
  - Records a file the platform kept from a reference because the file's own licence permits redistributing it (`design/FR-194`), before its bytes are written. Distinct from `:reserve` so the provenance is set by the action rather than accepted (`assets/FR-003`), and distinct from `:generated` because the work is the foundry's, not the platform's. 
  - arg `filename`: `String`, nullable no
  - arg `media_type`: `String`, nullable no
  - change set_attribute(attribute: `:filename`, value: arg(filename))
  - change set_attribute(attribute: `:media_type`, value: arg(media_type))
  - change set_attribute(attribute: `:origin`, value: `:referenced`)
  - change set_attribute(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.DeriveKey`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`reserve_upload`** (`create`)
  - Reserves an asset a person's browser uploads straight to the store (`assets/FR-016`): refuses a declared size over the asset ceiling, derives the key and starts its multipart upload. The media type is unknown until `:confirm_upload` reads the stored bytes. 
  - arg `declared_size`: `Integer`, nullable no
  - arg `filename`: `String`, nullable no
  - validate `Axonn.Assets.Validations.UnderCeiling`
  - change set_attribute(attribute: `:filename`, value: arg(filename))
  - change set_attribute(attribute: `:declared_size`, value: arg(declared_size))
  - change set_attribute(attribute: `:media_type`, value: `"application/octet-stream"`)
  - change set_attribute(attribute: `:origin`, value: `:uploaded`)
  - change set_attribute(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.DeriveKey`
  - change `Axonn.Assets.Changes.StartUpload`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`discard`** (`destroy`, primary)
  - Removes the record. ⚠️ The object is removed first and the record last (`assets/FR-006`), and that ordering lives in the domain function rather than here -- a destroy that also deleted bytes would make the record the thing that vanishes when the object store is the thing that failed. 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`abandoned`** (`read`)
  - Reserved assets in every tenant whose upload was never confirmed by `cutoff`, oldest first, a batch at a time (`assets/FR-017`). 
  - arg `cutoff`: `UtcDatetimeUsec`, nullable no
  - filter `(state == :reserved) and (inserted_at < {:_arg, :cutoff})`
  - prepare build(options: `[sort: [inserted_at: :asc], limit: 500]`)
- **`for_project`** (`read`)
  - The assets of one project that are actually available -- `:stored` only. A row whose bytes were never confirmed written is absent from this read rather than filtered out by its caller (`assets/FR-004`). 
  - arg `project_id`: `UUID`, nullable no
  - filter `(project_id == {:_arg, :project_id}) and (state == :stored)`
  - prepare build(options: `[sort: [inserted_at: :asc]]`)
- **`for_variant`** (`read`)
  - The asset holding one design variant's document, in any state.
  - arg `variant_id`: `UUID`, nullable no
  - filter `variant_id == {:_arg, :variant_id}`
- **`library`** (`read`)
  - The open project's stored assets as the library shows them (`studio/FR-326`): newest first, narrowed to one kind and to a search over filenames and generation prompts, a page at a time. 
  - arg `kind`: `Atom`, nullable no
  - arg `project_id`: `UUID`, nullable no
  - arg `q`: `String`, nullable yes
  - filter `(project_id == {:_arg, :project_id}) and (state == :stored)`
  - prepare `Axonn.Assets.Preparations.Library`
  - prepare build(options: `[sort: [inserted_at: :desc, id: :desc]]`)
- **`read`** (`read`, primary)
  - Every asset the caller's tenant can see, complete or not.
- **`staff_library`** (`read`)
  - One collection of the staff library (`assets/FR-020`): the house tenant's stored assets published in it and not withdrawn, from every tenant, newest first. 
  - arg `collection`: `String`, nullable no
  - filter `(collection == {:_arg, :collection}) and (state == :stored) and not is_nil(published_at) and is_nil(withdrawn_at)`
  - prepare build(options: `[sort: [published_at: :desc, id: :desc]]`)
- **`stored_any_tenant`** (`read`)
  - One stored asset by id, whatever its tenant. The tenant filter is bypassed on purpose, and the read policy still holds a caller that authorizes to its own tenant's rows and published library assets (`assets/FR-020`): a caller that reads across tenants otherwise does so with authorization off, after deciding the reader may see this asset (`assets/FR-009`). 
  - arg `id`: `UUID`, nullable no
  - filter `(id == {:_arg, :id}) and (state == :stored)`
- **`confirm_upload`** (`update`)
  - Completes a direct upload and stores the asset from what the store holds (`assets/FR-016`): its size must equal the declared size, its media type is read from its leading bytes and its checksum by streaming it. A refused type deletes the object and names the reason. 
  - validate attribute_equals(attribute: `:state`, value: `:reserved`)
  - change `Axonn.Assets.Changes.ConfirmUpload`
  - change `Axonn.Resource.Changes.ReportTenant`
- **`publish`** (`update`)
  - Publishes a stored house asset into a library collection (`assets/FR-020`); an operator's studio account only. 
  - arg `collection`: `String`, nullable no
  - validate attribute_equals(attribute: `:state`, value: `:stored`)
  - change set_attribute(attribute: `:collection`, value: arg(collection))
  - change set_attribute(attribute: `:published_at`, value: _opaque (function)_)
  - change set_attribute(attribute: `:withdrawn_at`, value: `nil`)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`record_poster`** (`update`) -- **escape hatch:** 1 inline change/validation
  - Notes that a design document's poster is stored beside its bytes, under a key derived from the asset's own (`studio/FR-326`). 
  - change function(fun: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`store`** (`update`)
  - The second half of the two-phase write: the bytes landed, and this is what landed. Moves the row to `:stored`, at which point `:for_project` will return it (`assets/FR-004`). 
  - arg `byte_size`: `Integer`, nullable no
  - arg `checksum`: `String`, nullable no
  - change set_attribute(attribute: `:byte_size`, value: arg(byte_size))
  - change set_attribute(attribute: `:checksum`, value: arg(checksum))
  - change set_attribute(attribute: `:state`, value: `:stored`)
  - change set_attribute(attribute: `:stored_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`
- **`withdraw`** (`update`)
  - Takes a published asset out of its collection (`assets/FR-020/S3`); an operator's studio account only. 
  - validate present(attributes: `[:published_at]`, exactly: `1`)
  - validate present(attributes: `[:withdrawn_at]`, exactly: `0`)
  - change set_attribute(attribute: `:withdrawn_at`, value: _opaque (function)_)
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  AshOban is performing this interaction
Then:
  authorize_if: action == :sweep_abandoned
  
When:
  action.type == :read
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  authorize_if: the asset is a published, unwithdrawn house asset
  
When:
  action in [:publish, :withdraw]
Then:
  authorize_if: actor is an enabled operator's studio account in its house tenant
  
When:
  action.type == :create
Then:
  authorize_if: the scope's tenant owns the target project
  
When:
  action.type == :update
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action.type == :destroy
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
```

### `Axonn.Assets.AssetTag`

**Multitenancy:** `:attribute`, attribute `:tenant_id`.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `asset_id` | `UUID` | no | yes | -- |
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `tag_id` | `UUID` | no | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |

#### Identities

- `one_attachment_per_pair`: `asset_id`, `tag_id`

#### Relationships

- `asset` (`belongs_to`) -> `Axonn.Assets.Asset`
- `tag` (`belongs_to`) -> `Axonn.Assets.Tag`

#### Actions

- **`attach`** (`create`)
  - Applies one of the tenant's words to one of its assets. Both sides are checked against the acting tenant (`assets/FR-007`). 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`detach`** (`destroy`, primary)
  - Removes the word from the asset, leaving both in place.
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - Every attachment the caller's tenant can see.

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action.type == :create
Then:
  authorize_if: the scope's tenant owns both the asset and the tag
  
When:
  action.type == :read
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action.type == :update
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action.type == :destroy
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
```

### `Axonn.Assets.Tag`

**Multitenancy:** `:attribute`, attribute `:tenant_id`.

#### Attributes

| Name | Type | Nullable | Public | Default |
|---|---|---|---|---|
| `id` | `UUIDv7` | no | yes | _opaque (function)_ |
| `inserted_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |
| `name` | `String` | no | yes | -- |
| `tenant_id` | `UUID` | no | yes | -- |
| `updated_at` | `UtcDatetimeUsec` | no | no | _opaque (function)_ |

#### Identities

- `one_row_per_word`: `tenant_id`, `name`

#### Actions

- **`create_tag`** (`create`)
  - Defines a word for this tenant's own use (`assets/FR-007`).
  - arg `name`: `String`, nullable no
  - change set_attribute(attribute: `:name`, value: arg(name))
  - change `Axonn.Resource.Changes.ReportTenant`
- **`delete_tag`** (`destroy`, primary)
  - Removes the word. ⚠️ Its attachments go with it, by the join's foreign key -- a tag row and its `Axonn.Assets.AssetTag` rows are one fact, and a surviving attachment naming a tag that no longer exists is a row nothing can render. 
  - change `Axonn.Resource.Changes.ReportTenant`
- **`read`** (`read`, primary)
  - Every tag the caller's tenant has defined.
- **`rename`** (`update`)
  - Changes what the word is, leaving every attachment intact.
  - arg `name`: `String`, nullable no
  - change set_attribute(attribute: `:name`, value: arg(name))
  - change `Axonn.Resource.Changes.ReportTenant`

#### Resource-level changes

Applied to every action of the matching type, not to one action.

- change `Axonn.Resource.Changes.Audit`

#### Policies

```
When:
  actor.platform_admin? == true
Then:
  authorize_if: always true
  
When:
  actor is an enabled operator
Then:
  authorize_if: always true
  
When:
  action.type == :create
Then:
  authorize_if: the tenant_id written is the scope's own
  
When:
  action.type == :read
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action.type == :update
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
  
When:
  action.type == :destroy
Then:
  authorize_if: tenant_id == {:_context, :tenant_id}
```

<!-- ash-derived:end -->
