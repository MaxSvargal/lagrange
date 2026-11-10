## Why

A product that accepts files from people must not hand one member's
infected file to another. The platform's upload path
(`Lagrange.Assets.store_upload/4`, `start_upload/4`) decides from the
bytes what kind a file is (`assets/FR-002`) but never asks a virus
scanner, and `lagrange_host` has no role that runs one. RESHER runs
clamd through its own scanner (`lib/resher/files/scanner/clamd.ex`) and
would lose that check by moving its uploads onto the platform.

## What Changes

- A `lagrange_host` role `antivirus` that installs and runs clamd and
  its signature updater, listening on a local Unix socket the product's
  account may read, under a memory limit the host's budget counts. A
  host declares it with one host variable; a host that does not declare
  it is unchanged.
- The host's alerting watches clamd and the age of its signatures, and
  fires when clamd stops answering or the signatures are older than
  three days.
- `lagrange_storage` takes a scanner as a module by config: a behaviour
  with a clamd adapter (INSTREAM over the socket) and a fake for tests.
  With no scanner configured, uploads behave as today.
- With a scanner configured, every stored file is scanned before it
  becomes visible. An infected file is refused by name and leaves
  neither row nor object.
- While the scanner does not answer, new uploads are refused with a
  message that says uploads are paused and why, and an alert fires.
  Files already stored are served as before.

## Non-Goals

- Rescanning files already stored when signatures change.
- Scanning files a run or an agent produced (`assets/FR-011`); only
  files a person uploads.
- A scanner other than clamd on the host. The behaviour admits one; this
  change ships the clamd adapter only.
- Quarantining an upload until the scanner is back (design, Open
  Questions).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-299`, the antivirus role.
- `assets`: adds `assets/FR-025`, scanning uploads and refusing them
  while the scanner is down.

## Impact

- `lagrange_host`: role `priv/ansible/roles/antivirus`, its entry in
  `roles.exs`, an alerting check, the memory budget of the preflight,
  a Molecule scenario.
- `lagrange_storage`: `Lagrange.Storage.Scanner` behaviour, a clamd
  adapter, a fake, config read in its Config module;
  `Lagrange.Assets.store_upload/4`, `start_upload/4` and the confirm of
  a direct upload call it.

## Consumers

- RESHER: `lib/resher/files/scanner/clamd.ex` with
  `lib/resher/files/scanner.ex`, and the clamd it configures in
  `config/runtime.exs`. It drops both for the platform's scanner and
  role.
- Axonn: its project assets go through `Lagrange.Assets.store_upload/4`;
  it configures no scanner and keeps today's path until it declares the
  role.

Cost: one role, one behaviour with two adapters, one config key, one
scan call on the upload path, about 1 GiB of resident memory for clamd
on a host that declares it.
Escape hatch: leave the scanner unset and the role undeclared; uploads
work as today.
