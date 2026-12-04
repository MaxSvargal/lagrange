## ADDED Requirements

### Requirement: `accounts/FR-095` - the sign-in throttle counts its windows by the platform clock

The throttle of `accounts/FR-049` SHALL count attempts and state waits
by `Lagrange.Engine.Clock`: a clock bound to the process, else one the
test kit froze, else the system clock. Its limits and windows SHALL be
those of `accounts/FR-049`.

#### Scenario: the wait is stated by a frozen clock {#accounts/FR-095/S1}
- **GIVEN** the clock frozen 30 seconds before the next wall-clock hour ends, and five reset requests for one address from five clients
- **WHEN** a sixth request for that address comes
- **THEN** it is refused with a wait of 30 seconds

#### Scenario: advancing the clock past the window admits again {#accounts/FR-095/S2}
- **GIVEN** the clock frozen at the start of the next hour and the address's hour window full
- **WHEN** the clock advances by one hour
- **THEN** the next request goes ahead

#### Scenario: hits do not split across a window by the wall clock {#accounts/FR-095/S3}
- **GIVEN** the clock frozen one second before the next minute ends
- **WHEN** a reset is requested twice for one address and client while the wall clock crosses the minute
- **THEN** the second is refused
