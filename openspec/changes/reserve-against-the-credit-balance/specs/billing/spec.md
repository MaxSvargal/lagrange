## ADDED Requirements

### Requirement: `billing/FR-032` — a reservation holds credits from the balance atomically

A caller SHALL reserve a number of credits for a tenant under a key. The hold SHALL come
in one transaction per tenant from its plan's included credits left, then from its
unexpired grants soonest-expiring first, and SHALL be taken whole or not at all. A refused
reservation SHALL hold nothing and SHALL say how many credits it fell short. A second call
with the same key and amount SHALL return the first reservation, and with another amount
SHALL be refused. Held credits SHALL not be spendable by anything else until they return.

#### Scenario: two reservations cannot share one balance {#billing/FR-032/S1}
- **GIVEN** a tenant with a balance of 100
- **WHEN** two reservations of 80 run at the same moment
- **THEN** exactly one succeeds, and the other is refused, short by 60

#### Scenario: a hold follows the order {#billing/FR-032/S2}
- **GIVEN** a tenant with 20 included credits left, a grant of 30 expiring in March and one of 50 expiring in June
- **WHEN** it reserves 60
- **THEN** the hold takes 20 included, 30 from March and 10 from June

#### Scenario: a short balance holds nothing {#billing/FR-032/S3}
- **GIVEN** a tenant with a balance of 30
- **WHEN** it reserves 50
- **THEN** the reservation is refused, short by 20, and its grants and standing are unchanged

#### Scenario: a repeated press reserves once {#billing/FR-032/S4}
- **WHEN** a tenant reserves 40 under one key twice, and then 50 under that key
- **THEN** the second returns the first reservation, the balance fell by 40, and the third is refused

### Requirement: `billing/FR-033` — a reservation settles by part and returns the rest

A caller SHALL settle a reservation in named parts, and a part SHALL settle once. Settled
credits SHALL be capped at what is held, and an excess SHALL be reported to operators and
never drawn from the tenant. Closing a reservation SHALL return what was not settled to the
sources it came from, the latest-expiring first. Credits returned to a grant that expired
during the hold SHALL come back as a new grant naming its source, spendable for the configured
window. A reservation still open past its hold time SHALL be released in full and reported to
operators, and a part settled after that SHALL charge nothing.

#### Scenario: a part settles once {#billing/FR-033/S1}
- **GIVEN** a reservation of 50
- **WHEN** part `a` settles at 20 twice
- **THEN** the reservation's settled credits are 20

#### Scenario: closing returns the rest {#billing/FR-033/S2}
- **GIVEN** a reservation of 60 that took 30 from a March grant and 30 from a June grant
- **WHEN** it settles 40 in parts and closes
- **THEN** June gets 20 back and March gets nothing

#### Scenario: a grant that expired during the hold {#billing/FR-033/S3}
- **GIVEN** a reservation holding 30 from a grant that expires before the reservation closes, with a window of 30 days
- **WHEN** it closes with nothing settled
- **THEN** a new grant of 30 names its source and expires 30 days from now, and the expired grant stays expired

#### Scenario: a part larger than the hold is capped {#billing/FR-033/S4}
- **GIVEN** a reservation of 10
- **WHEN** part `a` settles at 14
- **THEN** settled credits are 10, the tenant's balance fell by 10, and an operator event names the excess of 4

#### Scenario: an abandoned reservation is released {#billing/FR-033/S5}
- **GIVEN** a reservation of 10, open past its hold time
- **WHEN** the sweep runs, and then part `a` settles at 10
- **THEN** the balance is back up by 10, an operator event names the release, and the late part charges nothing

## MODIFIED Requirements

### Requirement: `billing/FR-023` — credits are spent from the allowance, then grants by expiry, then overage

A tenant's consumption in a period SHALL be drawn, in order, from:

1. its plan's included credits;
2. its unexpired grants, the soonest-expiring first;
3. overage, where its plan bills overage.

Credits held by a reservation (`billing/FR-032`) SHALL count as spent for this order until
they return. A grant's credits left SHALL never go below zero. An expired grant's
credits left SHALL no longer count. Buying a pack while a run is parked at
`:budget_reached` SHALL lift that gate, recorded as a lift by purchase
(`metering/FR-037`), and the run SHALL continue.

#### Scenario: grants are spent soonest-expiring first {#billing/FR-023/S1}
- **WHEN** a tenant past its allowance holds grants expiring in March and in June, and spends 100 credits
- **THEN** the March grant's credits left fall by 100 and the June grant's are unchanged

#### Scenario: a purchase resumes a parked run {#billing/FR-023/S2}
- **WHEN** a run is parked at `:budget_reached` and the tenant buys a pack
- **THEN** the gate is lifted with the purchase as its reason and the run continues

#### Scenario: a held credit is not drawn again {#billing/FR-023/S3}
- **GIVEN** a tenant on a plan with no overage price, whose only grant of 50 is held whole by a reservation
- **WHEN** a model call's metered consumption of 10 credits past its allowance is drawn
- **THEN** the draw takes nothing from the grant, and its standing is at the hard limit
