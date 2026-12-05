## ADDED Requirements

### Requirement: `coding-loop/FR-2038` - a profile key this loop does not know is ignored, not refused

The refusal of `coding-loop/FR-140` SHALL apply only to a key of the product's `loop:` settings and to a key the loop knows with a value it rejects. A key the running loop knows neither as a host profile key nor as a `loop:` setting SHALL NOT refuse the profile: the loop SHALL ignore it, SHALL log one warning per start naming the key and the profile's path, and `status` SHALL list it under the profile block as ignored. Every other key of the profile SHALL apply as if the ignored key were absent.

#### Scenario: a key from a newer loop {#coding-loop/FR-2038/S1}
- **GIVEN** a host profile holding `lanes: 2` and `future_knob: [every_minutes: 5]`, a key this loop does not know
- **WHEN** `status --json` runs and `watch` starts
- **THEN** both succeed, the profile block reports lanes 2 from the profile and lists `future_knob` as ignored, and the watch log holds one warning naming `future_knob` and the profile's path

#### Scenario: a behaviour key still refuses {#coding-loop/FR-2038/S2}
- **GIVEN** a host profile holding `repairs: 5`, a key of the product's `loop:` settings
- **WHEN** `watch` starts
- **THEN** it refuses, naming `repairs` and the profile's path, as `coding-loop/FR-140/S1` requires, and no run starts

#### Scenario: a known key with a bad value still refuses {#coding-loop/FR-2038/S3}
- **GIVEN** a host profile holding `lanes: "many"`
- **WHEN** `status --json` runs
- **THEN** it refuses, naming `lanes` and the profile's path
