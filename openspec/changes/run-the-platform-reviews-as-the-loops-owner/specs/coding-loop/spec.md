## ADDED Requirements

### Requirement: `coding-loop/FR-12433` - a review without a report says why, in one item

When a review's session (`coding-loop/FR-1906`, `coding-loop/FR-1907`) ends and leaves no report, the review's inbox item
SHALL read `report not written: WHY`, and the command SHALL print the same WHY to its error output and exit 1. WHY SHALL be
the session's error, or `the session ended and wrote no REVIEW.md` when it had none. Opening a review's item SHALL close
each open item of the same kind of review that holds no report, and SHALL leave each that holds one.

#### Scenario: a second miss takes the place of the first {#coding-loop/FR-12433/S1}
- **GIVEN** a daily review whose session was refused with `every account is held until 14:00`, and one a day later whose session ended with no report
- **WHEN** the second review ends
- **THEN** one `review` item is open, that of the second day, and it reads `report not written: the session ended and wrote no REVIEW.md`

#### Scenario: a report that waits for its reader stays {#coding-loop/FR-12433/S2}
- **GIVEN** an open item of a daily review that wrote its report
- **WHEN** the next day's review ends with no report
- **THEN** both items are open
