## ADDED Requirements

### Requirement: `admin-console/FR-064` — operators read each product experiment's result per variant

The admin console SHALL list every declared experiment and flag with its
version, weights, control and any conclusion or force from the deployment,
and SHALL show, for a chosen experiment and period, per variant: browsers
enrolled, each goal's count and rate with a 95% Wilson interval, and,
against the control, the relative lift and a two-sided two-proportion
z-test p-value. It SHALL warn of a sample ratio mismatch when a chi-square
test of enrolments against the weights gives p < 0.001. The figures SHALL
match the published values of a reference computation to four decimal
places of a proportion.

#### Scenario: the figures match the reference table {#admin-console/FR-064/S1}
- **WHEN** an experiment with control `a` has, in the period, `a` 1 000 enrolled with 100 `brief` and `b` 1 000 enrolled with 130 `brief`
- **THEN** the page shows `a` at 10.00% (8.29%–12.02%), `b` at 13.00% (11.06%–15.23%), lift +30.0% and p 0.0355, and no ratio warning

#### Scenario: a skewed split raises the ratio warning {#admin-console/FR-064/S2}
- **WHEN** a 5000/5000 experiment has 1 000 enrolled in `a` and 1 200 in `b`
- **THEN** the page warns of a sample ratio mismatch

#### Scenario: a concluded experiment shows its conclusion {#admin-console/FR-064/S3}
- **WHEN** the deployment concludes `front` at `b`
- **THEN** the list shows `front` as concluded at `b`
