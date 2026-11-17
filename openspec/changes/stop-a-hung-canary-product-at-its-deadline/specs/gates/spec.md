## ADDED Requirements

### Requirement: `gates/FR-025` - a canary product is ended at its deadline

Each canary product SHALL have a deadline in minutes, its `timeout:` in
`ops/canary.exs` or 20 when it sets none, that bounds its whole build from
fetch to its last check. When the deadline passes, the canary SHALL end
the product's process group, record the product as failed at the step it
was in, and print a warning naming the product, the step and the minutes,
while the other products run on. A timed-out product SHALL count under the
`blocking:` rule as any other failure of it (`testing/FR-295`). The check
for a removed package SHALL take the same deadline per product.

#### Scenario: a hung product is ended {#gates/FR-025/S1}
- **GIVEN** two canary products, the first with `timeout:` set low and a `test` step that never ends, the second healthy
- **WHEN** the canary runs
- **THEN** it prints a warning naming the first product, `test` and the minutes, records it failed at `test`, leaves no process of its group running, reports the second as passed, and exits as a warning

#### Scenario: a blocking product times out {#gates/FR-025/S2}
- **GIVEN** a blocking canary product whose `test` step never ends, with `timeout:` set low
- **WHEN** the canary runs
- **THEN** the step fails and names the product and `test`

#### Scenario: the default deadline {#gates/FR-025/S3}
- **GIVEN** a canary product with no `timeout:`
- **WHEN** the canary runs it
- **THEN** it prints a deadline of 20 minutes for that product
