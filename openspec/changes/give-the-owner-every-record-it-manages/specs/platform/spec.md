## ADDED Requirements

### Requirement: `platform/FR-229` - the owner sees and changes every row of an entity the plan gives them

When a plan entity says `"owner_page": true`, the generated application
SHALL serve an owner page for it in the owner area, linked from
`/owner`, that lists every row of the entity whoever wrote it, and that
offers each of the plan's update and delete operations on the entity
for each row, each acting on the server. Nobody outside the owner area
SHALL gain access to a row through that page or its policy.

#### Scenario: the owner cancels a booking another person made {#platform/FR-229/S1}
- **GIVEN** a generated application with an entity `Booking` marked `owner_page`, an update operation `cancel_booking`, and a booking a visitor made
- **WHEN** the owner opens `/owner/bookings` and runs `cancel_booking` on that booking
- **THEN** after a reload the booking shows as cancelled, and the visitor's own page shows it cancelled

#### Scenario: every owner's rows are listed {#platform/FR-229/S2}
- **GIVEN** the application of S1 with bookings of two visitors and one signed-in account
- **WHEN** the owner opens `/owner/bookings`
- **THEN** all three bookings are listed

#### Scenario: a signed-in person gains nothing {#platform/FR-229/S3}
- **GIVEN** the application of S1 and a signed-in person who is not the owner
- **WHEN** they open `/owner/bookings` and submit `cancel_booking` on another person's booking through the ordinary page
- **THEN** the owner page asks for the owner password, and the ordinary submission is refused
