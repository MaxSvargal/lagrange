## ADDED Requirements

### Requirement: `billing/FR-035` - renewal settles the six cases the failed-payment schedule left open

These rules complete `billing/FR-004`, `billing/FR-006` and
`billing/FR-029` where they name no number.

- A billing period SHALL be one calendar month: it ends on the day of the
  month it started, or on the month's last day when that month is shorter,
  never after a fixed count of days.
- A new period SHALL start its renewal attempts at 1, whichever attempt
  paid the period before it.
- The tenant's payment through the provider's confirmation link, the pay
  link of a prepaid period included, SHALL NOT count as a renewal attempt.
  A paid one settles the period. A declined one leaves the attempt counter,
  the next scheduled attempt and the past-due state as they were.
- A declined renewal charge SHALL show the tenant the reason the bank gave,
  or "declined" when it gave none, followed by the advice to check the card.
- A subscription still active when its grace period ends with no charge
  stored for the period it renews SHALL lapse as an unpaid past-due one
  does: the paid terms end, the tenant is on the free plan, and nothing is
  deleted.
- A move to a plan whose price in the subscription's currency is 0 SHALL
  take effect at the period's end: the plan stays until then, nothing is
  refunded, and the next period is on the plan that costs 0 with no charge
  for its price.

#### Scenario: a period ends one calendar month after it starts {#billing/FR-035/S1}
- **WHEN** a period that started on 15 March 2027 is paid, and so is one that started on 31 January 2027
- **THEN** the first ends on 15 April 2027, 31 days later, and the second on 28 February 2027

#### Scenario: a new period starts at attempt 1 {#billing/FR-035/S2}
- **WHEN** a past-due subscription's third renewal attempt is paid
- **THEN** the next period starts at the old period's end and its first charge is attempt 1

#### Scenario: a payment through the link is not an attempt {#billing/FR-035/S3}
- **WHEN** a past-due subscription on attempt 2, its next attempt scheduled, has a declined payment the tenant made through the provider's link
- **THEN** it stays past due on attempt 2 with the same next attempt
- **AND** when a later payment through the link is paid, the period is settled and the next one starts at the old period's end

#### Scenario: the bank's reason comes with the advice to check the card {#billing/FR-035/S4}
- **WHEN** a renewal charge is declined with the bank's reason "card expired"
- **THEN** studio settings shows "card expired" followed by the advice to check the card
- **AND** a charge declined with no reason shows "declined" followed by the same advice

#### Scenario: an active subscription with no charge lapses at the grace end {#billing/FR-035/S5}
- **WHEN** an active Pro subscription's period ended more than seven days ago and no charge is stored for the period it renews
- **THEN** renewal ends its paid terms, the tenant is on the free plan, and its projects are kept

#### Scenario: a move to a plan that costs 0 waits for the period's end {#billing/FR-035/S6}
- **WHEN** a Pro tenant halfway through its period moves to a plan whose price is 0
- **THEN** the plan stays Pro until the period ends, and nothing is refunded
- **AND** at the period's end the next period is on the plan that costs 0 and the provider receives no charge for its price
