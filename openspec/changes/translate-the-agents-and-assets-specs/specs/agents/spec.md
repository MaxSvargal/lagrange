## MODIFIED Requirements

### Requirement: `agents/FR-489` — a product declares which of a flow's artifacts are deliverables, and how each is named

A product SHALL be able to declare, for each of its flows, deliverables:
produced artifact types, each with a file name pattern over the run's
inputs, the map item's index and key, the variant, and the type's
extension. When a run produces an artifact of a deliverable type, its
file name SHALL be recorded, made unique within the run by a numeric
suffix. A deliverable type the flow never produces SHALL fail compilation
of the product's declaration. A name SHALL contain no path separator and no control character,
and is cut to 120 bytes before its extension.

#### Scenario: names come from the inputs {#agents/FR-489/S1}
- **WHEN** a flow declares `video` with the pattern `{product}-{format}` and a run with product "\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}" (Russian "teapot", in Cyrillic) produces videos for formats `wb` and `ozon`
- **THEN** the deliverables are named `\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-wb.mp4` (Russian "teapot", in Cyrillic) and `\u{0427}\u{0430}\u{0439}\u{043D}\u{0438}\u{043A}-ozon.mp4`

#### Scenario: a clash gets a suffix {#agents/FR-489/S2}
- **WHEN** two map items produce the same file name
- **THEN** the second is named with `-2` before its extension
