## ADDED Requirements

### Requirement: `billing/FR-1961` - an order is priced by its sources, never by the buyer

An order SHALL take every line's price and title from its source at
placement, SHALL ignore any price the buyer sends, and SHALL compute its
total as its line subtotals, then one promo code, then delivery, in the
currency's minor unit, never below zero.

#### Scenario: a sent price is ignored {#billing/FR-1961/S1}
- **WHEN** a buyer places an order for item "candle" priced 900 by its source and sends a price of 1
- **THEN** the line is 900 and the total is computed from it

#### Scenario: totals add up {#billing/FR-1961/S2}
- **WHEN** any generated lines, promo code and delivery rate are totalled
- **THEN** the total equals the subtotals minus the discount plus delivery, is never negative, and a percentage rounds half up once

### Requirement: `billing/FR-1962` - a placed order holds what it sells until it is paid or released

Placing an order SHALL hold every line through its source and the promo
code's use in one transaction, or hold nothing. An order not paid within
its hold time SHALL be released, giving back every hold and the use. A
payment fetched paid for a released order SHALL take its holds again and
become paid when every source still has them, and SHALL otherwise stay
released and start a refund once.

#### Scenario: the last item is sold once {#billing/FR-1962/S1}
- **WHEN** a hundred buyers place orders for the last item at once
- **THEN** one order is placed and the others are refused as sold out

#### Scenario: an unpaid order gives its item back {#billing/FR-1962/S2}
- **WHEN** an order awaiting payment passes its hold time of 30 minutes
- **THEN** it is released and its stock and promo use are back

#### Scenario: a late payment is refunded {#billing/FR-1962/S3}
- **WHEN** a released order's last item was sold to another buyer and its payment is fetched paid
- **THEN** the order stays released and a refund of that payment is started once

#### Scenario: a late payment still gets its item {#billing/FR-1962/S4}
- **WHEN** a released order's payment is fetched paid and its items are still in stock
- **THEN** the order takes them again and is paid

### Requirement: `billing/FR-1963` - a promo code applies within its rules and is spent once per use

A promo code SHALL apply only within its window, above its minimum, to
the lines it names, within its total and per-buyer limits, and only one
code SHALL apply to an order. A refused code SHALL name its reason to the
buyer and SHALL NOT stop the order.

#### Scenario: the last use is spent once {#billing/FR-1963/S1}
- **WHEN** a code with one use left is applied by two orders placed at once
- **THEN** one order gets the discount and the other is placed at full price, told the code is used up

#### Scenario: a code outside its rules {#billing/FR-1963/S2}
- **WHEN** an expired code, a code below its minimum and a code a buyer already used once with `per_buyer: 1` are applied
- **THEN** each order is placed at full price with the code's own reason

### Requirement: `billing/FR-1964` - an order is paid in full, by a deposit, or on receipt

An order SHALL be paid in full online, by a deposit online with the rest
marked received on fulfilment, or wholly on receipt. A deposit SHALL be a
fixed amount or a percentage, never above the total. An order paid on
receipt SHALL hold its lines from placement until it is fulfilled or
cancelled.

#### Scenario: a booking takes a deposit {#billing/FR-1964/S1}
- **WHEN** an order of 3000 with a 30 % deposit is paid online and then fulfilled
- **THEN** 900 is paid online, the order is `deposit_paid`, and fulfilment records 2100 received

#### Scenario: pay on pickup {#billing/FR-1964/S2}
- **WHEN** an order is placed to pay on receipt
- **THEN** it is `confirmed` with its lines held and no payment started

### Requirement: `billing/FR-1965` - a digital good is delivered by a signed link that expires and counts its uses

A paid line of kind `download` SHALL give the buyer a link signed with
the store's secret, valid for its days and uses (7 and 5 unless
declared). A link past either limit, altered, or of an unpaid or
refunded order SHALL be refused, and the buyer SHALL be able to ask for
a new one from the order's page.

#### Scenario: the sixth download is refused {#billing/FR-1965/S1}
- **WHEN** a link is used five times and then a sixth
- **THEN** the sixth is refused with a way to ask for a new link

#### Scenario: a refunded order's link stops {#billing/FR-1965/S2}
- **WHEN** a paid order is refunded and its link is used
- **THEN** it is refused

### Requirement: `billing/FR-1966` - a plan line starts a subscription whose access follows its payments

A line of a plan SHALL start a subscription through a provider that
states `recurring`: the first payment saves the method at the provider,
each period renews by a charge of the saved method, and access SHALL be
active until the period's end, past due for 3 days after a failed
renewal, then ended. A buyer who cancels SHALL keep access to the end of
the paid period.

#### Scenario: a failed renewal, then a paid retry {#billing/FR-1966/S1}
- **WHEN** a monthly renewal fails and the retry on day 1 succeeds
- **THEN** access is past due for one day, then active for the new period

#### Scenario: cancelling keeps the paid period {#billing/FR-1966/S2}
- **WHEN** a buyer cancels on day 10 of a 30-day period
- **THEN** access stays active until day 30, no renewal is charged, and it ends then

### Requirement: `billing/FR-1967` - the platform's own plans and credit packs take promo codes through the same core

Lagrange's billing SHALL apply a promo code to a plan's first payment or
a credit pack through `order_core`'s adjustments, with the same rules,
reasons and use counting as `billing/FR-1963`.

#### Scenario: a code on a credit pack {#billing/FR-1967/S1}
- **WHEN** a tenant buys a 1000-credit pack priced 5000 with a 20 % code
- **THEN** the payment started is 4000, and the code's use is counted when it is paid
