## Context

`Lagrange.Assets.store_upload/4` inspects the bytes
(`Lagrange.Storage.Content.media_type/1`), reserves a row, puts the
object and marks the row stored. `start_upload/4` reserves a row and
hands out presigned part URLs; the bytes go to the object store
directly and `confirm_upload` marks the row stored. A row that is not
`:stored` is never listed or served (`assets/FR-004`). `lagrange_host`
roles are listed in `priv/ansible/roles/roles.exs`; `alerting` owns the
watch and heartbeat timers and the alert script.

## Goals / Non-Goals

**Goals:**
- A person never reads a file the scanner has not passed.
- A host that does not take uploads pays nothing.

**Non-Goals:**
- Scanning inside the object store.

## Decisions

**D1. The scan sits before `:stored`.** For `store_upload/4` the bytes
are in memory, so the scan runs after the media-type check and before
the reserve, as the inspection does, so a refusal writes nothing
(`assets/FR-002`'s rule). For a direct upload the scan runs in
`confirm_upload` on the object streamed back from the store; an
infected object is deleted and the row stays unserved. Alternative:
scan after `:stored` and hide the asset. Rejected: a stored asset is
served by definition, so it would need a second visibility flag.

**D2. The scanner is a behaviour taken by config.**
`Lagrange.Storage.Scanner` has one callback, `scan(Enumerable.t(binary))
:: :clean | {:infected, signature} | {:error, reason}`, read from
`config :lagrange_storage, :scanner` in the package's Config module.
`Scanner.Clamd` speaks clamd's `zINSTREAM` with 64 KiB chunks over a
Unix socket path or a host and port; `Scanner.Fake` answers by a
marker in the bytes for tests. This is RESHER's shape
(`lib/resher/files/scanner.ex`), extracted.

**D3. A scanner that does not answer refuses new uploads.** The owner
asked for this: accepting an unscanned file would let it reach other
members, which is the security harm the user rule allows a refusal for.
`start_upload/4` asks the adapter's `ping/0` first, cached for 10 s, so
a member is refused before sending parts, not after. The refusal is
`{:error, :scanner_unavailable}`, which the web layer words as
"Uploads are paused: the file scanner is not answering. Try again in a
few minutes." An alert fires with `resolves: :condition`, resolved by
the next successful scan; task 1.3 checks whether `lagrange_storage`
may call `Lagrange.Observability` under the layer rules, and otherwise
emits a telemetry event that the observability package turns into the
alert.

**D4. The role.** `roles/antivirus` installs `clamav-daemon` and
`clamav-freshclam` from the distribution, writes `clamd.conf` with
`LocalSocket /run/clamav/clamd.ctl`, `LocalSocketGroup <product>` and
`LocalSocketMode 660`, no TCP listener, and a systemd drop-in with
`MemoryMax=` from `lagrange_antivirus_memory` (default `1536M`). It is
declared with `lagrange_antivirus: true` in host vars, listed in
`roles.exs` for the tenant play only, and its memory joins the
preflight's budget sum. `lagrange_clamav_mirror` (default
`database.clamav.net`) renders the one `DatabaseMirror` line of
`freshclam.conf` (SCR-001). `alerting` gains a check that runs `clamdscan
--ping 1` and reads `daily.cld`/`daily.cvd`'s age.

Enforcement: `assets/FR-025` S1 to S5 in `lagrange_storage`'s suite
with the fake and a socket stub; `deployment/FR-299` S1 to S3 as a
Molecule scenario run from `antivirus_role_test.exs` under
`:integration_docker`.

### Reuse record

- RESHER's `Resher.Files.Scanner` and `Scanner.Clamd`: extracted as D2.
- `Lagrange.Storage.Content`: kept; the scan runs after it.
- `assets/FR-004`'s unserved non-stored rows: reused for the direct
  upload path (D1).
- `roles/alerting` and `Lagrange.Observability` alerts: reused for the
  down and stale alerts (D3, D4).
- The preflight memory budget of `harden-the-shared-host`: reused for
  clamd's limit.
- A Hex clamd client: not searched in this draft; task 1.4 checks the
  installed deps and Hex before writing the adapter, and adopts one that
  streams `zINSTREAM` over a Unix socket.

## Risks / Trade-offs

- [clamd takes about 1 GiB resident and a minute to load signatures at
  boot] → uploads are refused for that minute with D3's message; the
  memory limit is counted in the budget so the preflight refuses a host
  that cannot hold it.
- [A large direct upload is streamed back for the scan] → it costs one
  read of the object; clamd's `StreamMaxLength` is set to the product's
  largest accepted upload, and a file over it is refused by name.
- [Signature updates fail silently] → the three-day age alert.

## Migration Plan

Lagrange first. A product declares the role, converges, then sets the
scanner in its runtime config. Rollback: unset the scanner; the role
can stay.

## Open Questions

- Whether a down scanner should quarantine new uploads (accept, keep
  unserved, scan when it is back) instead of refusing them. It serves
  the person better and harms no one, but the owner asked for refusal;
  this design follows the owner and records the alternative.
