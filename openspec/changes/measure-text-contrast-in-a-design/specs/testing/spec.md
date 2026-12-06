## ADDED Requirements

### Requirement: `testing/FR-2046` - each visible text box carries the colour behind it

For each visible text fact at each measured width, the structure facts SHALL
record the text colour and the effective background: the opaque colour
composited from the box and its ancestors, or, when an image, a gradient, a
canvas or a video lies behind the box, the median colour sampled from that
width's screenshot over the box. A box whose background cannot be sampled
SHALL be recorded as unmeasured, never given a guessed colour.

#### Scenario: plain text reads its flat background {#testing/FR-2046/S1}
- **GIVEN** a fixture page of grey text on a white card on a dark page
- **WHEN** the facts are collected
- **THEN** the text fact's background is the card's white

#### Scenario: text over an image reads the screenshot {#testing/FR-2046/S2}
- **GIVEN** a fixture page of text over a solid red image
- **WHEN** the facts are collected and the screenshot sampled
- **THEN** the text fact's background is that red

#### Scenario: text over a canvas reads the screenshot {#testing/FR-2046/S3}
- **GIVEN** a fixture page of text over a canvas filled with one colour
- **WHEN** the facts are collected and the screenshot sampled
- **THEN** the text fact's background is the canvas colour

#### Scenario: an unreadable background is unmeasured {#testing/FR-2046/S4}
- **GIVEN** a text fact over an image whose pixels are the text colour throughout
- **WHEN** the screenshot is sampled
- **THEN** the fact is unmeasured and no colour is recorded for it

### Requirement: `testing/FR-2047` - text below WCAG AA yields a contrast finding

For each measured text fact the recorder SHALL compute the WCAG 2.x contrast
ratio of its colour on its background and SHALL emit a `contrast` finding,
in the shape of an `overlap` finding with the ratio and the floor, when the
ratio is under 4.5, or under 3 for text of at least 24 px, or at least 19 px
at weight 700 or more. An unmeasured fact SHALL emit none and be counted.

#### Scenario: grey on white under the floor {#testing/FR-2047/S1}
- **GIVEN** 16 px text of `#999999` on `#ffffff` (ratio 2.85)
- **WHEN** the findings are computed
- **THEN** one `contrast` finding names the element, the width, 2.85 and the floor 4.5

#### Scenario: large text has the lower floor {#testing/FR-2047/S2}
- **GIVEN** 24 px text of `#777777` on `#ffffff` (ratio 4.48)
- **WHEN** the findings are computed
- **THEN** it yields none, and the same text at 16 px yields one

#### Scenario: text over an image is judged on the sample {#testing/FR-2047/S3}
- **GIVEN** the fixtures of `testing/FR-2046/S2` and `S3` with a text colour near the sampled colour
- **WHEN** the findings are computed
- **THEN** each yields a finding with the ratio of the sampled colour

#### Scenario: an unmeasured box emits none {#testing/FR-2047/S4}
- **GIVEN** the unmeasured fact of `testing/FR-2046/S4`
- **WHEN** the findings are computed
- **THEN** none emits and the unmeasured count is 1

### Requirement: `testing/FR-2048` - the recorder writes the contrast findings with its structure output

The shoot step SHALL write, beside the structure facts of each measured
width, the `contrast` findings and the unmeasured count, and SHALL not fail
a capture because of a finding.

#### Scenario: the output carries them {#testing/FR-2048/S1}
- **GIVEN** a fixture capture with one low-contrast text box
- **WHEN** the shoot step finishes
- **THEN** its output holds one finding for that width and the capture succeeds
