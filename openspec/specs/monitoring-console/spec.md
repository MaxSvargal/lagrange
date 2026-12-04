# monitoring-console Specification

## Purpose
TBD - created by archiving change record-the-delivery-figures-the-console-reads. Update Purpose after archive.

## Requirements

### Requirement: `monitoring-console/FR-011` - the Delivery page shows how work flows from approval to main

The console SHALL show a Delivery page with: the lead time from approval to landing, median and 90th percentile, and the tasks landed per day; the first-pass rate; the reds per day by cause (`verification/FR-1351`) with the share of false reds; the returns from the train per change; the tokens per landed task by model per day; the questions per change with their median answer time; the SCRs and the tasks rewritten after start per change; and the lane setup and compile time per day. It SHALL list the changes with a landed task in the range, each with its lead time, tasks, first-pass rate, returns, real and false reds, questions, answer time, SCRs, rewritten tasks and tokens per landed task. A figure with no events SHALL read `not collected`, not 0.

#### Scenario: false reds are shown apart {#monitoring-console/FR-011/S1}
- **GIVEN** a week with 6 `defect`, 3 `flaky` and 1 `overload` reds
- **WHEN** an operator opens Delivery
- **THEN** the reds chart shows the three causes and the page reads real reds 60 % and false reds 40 %

#### Scenario: a figure with no events is not zero {#monitoring-console/FR-011/S2}
- **GIVEN** no `lane_setup` event in the range
- **WHEN** an operator opens Delivery
- **THEN** the lane setup figure reads `not collected` and the compile time still shows from `gate_step` events
