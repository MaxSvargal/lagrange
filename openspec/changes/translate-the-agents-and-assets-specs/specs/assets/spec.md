## MODIFIED Requirements

### Requirement: `assets/FR-019` — a download streams under its file name, and a zip of several is built as it streams

A person SHALL be able to download a deliverable they may read through
the Studio byte path (`assets/FR-005`), as an attachment named by its
file name, encoded for non-ASCII names, with byte ranges honoured. A
person SHALL be able to download several deliverables as one zip.

The zip SHALL be written to the response as it is read from storage,
with the node's memory bounded independent of the total size, and
nothing staged in storage. Every entry SHALL be authorised when it is
added. An entry the person may no longer read SHALL be left out, and
the zip SHALL still open with every other entry. An entry whose bytes
cannot be read from storage SHALL end the response, and no further bytes
SHALL be sent.

#### Scenario: a non-ASCII name survives {#assets/FR-019/S1}
- **WHEN** a person downloads a deliverable named `\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-wb.mp4` (Russian "teapot", in Cyrillic)
- **THEN** the response is an attachment whose `filename*` decodes to `\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-wb.mp4` (Russian "teapot", in Cyrillic)

#### Scenario: a large zip stays within memory {#assets/FR-019/S2}
- **WHEN** a person downloads all of a run's deliverables, totalling 5 GB
- **THEN** the zip opens with every file intact, and the node's memory stays under a fixed bound throughout

#### Scenario: another tenant's run is refused {#assets/FR-019/S3}
- **WHEN** a person asks for the zip of another tenant's run
- **THEN** the request is refused like a missing run, and no byte is sent

### Requirement: `assets/FR-023` — every download keeps its file's name

Every response that hands a person a file SHALL name it with an
RFC 6266 disposition: an ASCII `filename` with quotes, backslashes and
control bytes removed or escaped, and a UTF-8 `filename*` carrying the
name exactly. This SHALL hold for a stored asset, a run's deliverable and
a zip of several. Whether the file is
rendered in place or saved stays the decision `assets/FR-008` makes.

#### Scenario: an asset with a Cyrillic name downloads under it {#assets/FR-023/S1}
- **GIVEN** a stored PDF asset whose file name is `\u{043E}\u{0431}\u{043B}\u{043E}\u{0436}\u{043A}\u{0430}.pdf` (Russian "cover", in Cyrillic)
- **WHEN** a member of its tenant downloads it
- **THEN** the response is an attachment whose `filename*` decodes to `\u{043E}\u{0431}\u{043B}\u{043E}\u{0436}\u{043A}\u{0430}.pdf` (Russian "cover", in Cyrillic), and whose `filename` is ASCII

#### Scenario: a name cannot split the header {#assets/FR-023/S2}
- **GIVEN** a stored asset whose file name contains a quote, a backslash and a line break
- **WHEN** it is downloaded
- **THEN** the response carries one `content-disposition` header, and no other header is added by the name
